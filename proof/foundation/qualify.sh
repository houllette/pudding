#!/bin/sh
# Runs only inside the offline qualification container, never on the host.
set -eu
umask 077
# Bound Lean workers within the launchers' CPU and PID limits.
export LEAN_NUM_THREADS=2 LYNX_JOBS=2
mkdir -p "$HOME" /scratch/work
cd /scratch/work

# Fail closed if the outer environment is not the one this recipe qualifies.
test "$(id -u)" != 0
test "$(cat /proc/sys/kernel/hostname)" != ""
test ! -e /var/run/docker.sock
test ! -e /run/podman/podman.sock
test -z "${GITHUB_TOKEN:-}${GH_TOKEN:-}${AWS_SECRET_ACCESS_KEY:-}"
if touch /inputs/write-probe 2>/dev/null; then exit 1; fi
if touch /opt/write-probe 2>/dev/null; then exit 1; fi
# Linux may register inactive tunnel devices even in a fresh network namespace.
network_probe='test -r /sys/class/net/lo/flags
for flags in /sys/class/net/*/flags; do
  test "$flags" = /sys/class/net/lo/flags && continue
  test "$(( $(cat "$flags") & 1 ))" -eq 0 || exit 1
done'
sh -ec "$network_probe"
# This is the same namespace mechanism required by lake check, not an opt-out.
bwrap --ro-bind / / --tmpfs /home --tmpfs /root --tmpfs /run/user \
  --tmpfs /tmp --dir /tmp/home --dev /dev --proc /proc --clearenv \
  --tmpfs /run --tmpfs /var --setenv HOME /tmp/home \
  --unshare-all --die-with-parent --new-session --chdir /tmp \
  /bin/sh -ec "$network_probe
  ! touch /opt/probe 2>/dev/null"
printf 'Outer read-only/network/credential probes and inner bwrap probe passed\n'

ulimit -a
uname -a
elixir --version
elixir -e 'IO.puts("OTP_RELEASE=" <> File.read!(Path.join([:code.root_dir(), "releases", System.otp_release(), "OTP_VERSION"]))); IO.puts("ERTS=" <> List.to_string(:erlang.system_info(:version)))'
lean --version
lake --version
bwrap --version
sha256sum /opt/lean/bin/lean /opt/lean/bin/lake
find /opt/lean -maxdepth 3 -type f \( -name '*checker*' -o -name '*lean4lean*' -o -name '*nanoda*' -o -name '*con-leche*' -o -name '*con-ron*' -o -name '*leanexport*' \) -exec sha256sum '{}' ';'
dpkg-query -W -f='${Package} ${Version}\n' > /out/os-packages.txt
sha256sum /opt/lean/LICENSE /opt/lean/LICENSES > /out/license-digests.txt
cp /opt/lean/LICENSE /out/lean-LICENSE.txt
cp /opt/lean/LICENSES /out/lean-LICENSES.txt

tar -xf /inputs/source.tar -C /scratch/work
test "$(cat lean-toolchain)" = leanprover/lean4:v4.36.0
test "$(uname -m)" = aarch64
elixir -e 'true = System.version() == "1.20.2"; true = String.trim(File.read!(Path.join([:code.root_dir(), "releases", System.otp_release(), "OTP_VERSION"]))) == "29.0.2"'
lean --version | grep -F 'version 4.36.0, aarch64-unknown-linux-gnu, commit 611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9'
# Use the checksum-pinned public Hex cache installed by the image bootstrap.
mkdir -p "$HEX_HOME"
cp -R /opt/hex/. "$HEX_HOME"
sha256sum /inputs/source.tar /inputs/qualify.sh \
  "$HEX_HOME/packages/hexpm/lynx-0.4.0.tar" > /out/input-digests.txt
find lib test/fixtures/projects/foundation/lib -type f -exec sha256sum '{}' ';' > /out/source-digests.txt

cd test/fixtures/projects/foundation
HEX_OFFLINE=1 mix deps.get --check-locked
# The consumer lock is checked in; --no-deps-check would conceal a broken dependency.
timeout 1200 mix compile --warnings-as-errors
FOUNDATION_OUTPUT=/out timeout 300 mix run --no-compile test/qualification_test.exs
cd /scratch/work
find test/fixtures/projects/foundation/_build -type f -name '*.beam' -exec sha256sum '{}' ';' > /out/beam-digests.txt
sha256sum -c /out/source-digests.txt
sha256sum /out/true/proof.ndjson > /out/export-digest.txt
# No sandbox bypass flag; all six checkers and full export closure must pass.
if timeout 600 lake --dir test/fixtures/projects/foundation/deps/lynx/Lean check --paranoid --from-export /out/true/proof.ndjson > /out/checker.log 2>&1; then
  cat /out/checker.log
else
  cat /out/checker.log
  exit 1
fi
for kernel in 'Lean paranoid' lean4lean nanoda con-leche con-ron 'Lean default'; do
  grep -F "$kernel kernel accepts the solution" /out/checker.log
done
# A malformed export must be rejected, not silently skipped or treated as proof.
printf '{invalid-json}\n' > /out/malformed.ndjson
set +e
timeout 60 lake --dir test/fixtures/projects/foundation/deps/lynx/Lean check --paranoid --from-export /out/malformed.ndjson > /out/malformed-checker.log 2>&1
status=$?
set -e
cat /out/malformed-checker.log
test "$status" = 1
grep -F 'kernel rejected the solution' /out/malformed-checker.log
if grep -E 'bwrap:|not found|Permission denied|Read-only file system' /out/malformed-checker.log; then
  exit 1
fi
printf 'FOUNDATION_GATE_PASSED\n'

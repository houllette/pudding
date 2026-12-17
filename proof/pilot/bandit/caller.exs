# Fixed-version integration check. No server, network, HPACK decoder or external request.
# This exercises the caller's additional HTTP/2 whitespace rule on finite samples.
alias Bandit.HTTP2.{Errors, Stream}
alias Bandit.HTTPTransport

true = Application.spec(:bandit, :vsn) == ~c"1.16.0"

read = fn value ->
  stream = Stream.init(self(), 1, 65_535, 65_535, 16_384)

  fields = [
    {":method", "GET"},
    {":scheme", "https"},
    {":authority", "example.org"},
    {":path", "/"},
    {"x-label", value}
  ]

  Stream.deliver_headers(self(), fields, true)

  try do
    {:ok, "GET", _, headers, _} = HTTPTransport.read_headers(stream)
    {"x-label", ^value} = List.keyfind(headers, "x-label", 0)
    :accepted
  rescue
    error in Errors.StreamError ->
      true = error.error_code == Errors.protocol_error()
      true = String.contains?(error.message, "Field value contains invalid characters")
      :rejected
  end
end

for value <- ["", "a b", "a\tb", "example"] do
  :accepted = read.(value)
end

for value <- [" a", "a ", "\ta", "a\t"] do
  true = Bandit.Headers.field_value_valid?(value)
  :rejected = read.(value)
end

for value <- [<<0>>, <<10>>, <<13>>, <<127>>] do
  false = Bandit.Headers.field_value_valid?(value)
  :rejected = read.(value)
end

IO.puts("Bandit HTTP/2 caller passed 4 valid, 4 edge-whitespace and 4 control-byte checks")

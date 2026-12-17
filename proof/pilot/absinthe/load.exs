# In this Mix VM only, add the study BEAMs after Mix has pruned non-project paths.
[dir] = System.argv()
true = Code.prepend_path(dir)

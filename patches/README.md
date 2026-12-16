# Patches

Every `*.patch` here is applied to the Wine source with `git apply`, in name order, before configure.
Name them with a number prefix, for example `0001-configure-i386-darwin.patch`.

If any patch is present, the build reruns `tools/make_requests`, `tools/make_specfiles`,
`tools/make_makefiles` and `autoreconf -fi`, so patches only need to touch the real sources
(`configure.ac`, `Makefile.in`, `*.c`), not the generated files.

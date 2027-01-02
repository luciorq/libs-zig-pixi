/* zig-jags (JAGS-D2): the file rjags loads for a JAGS module. rjags'
   load.module("<name>") stops unless <moddir>/<name>.so (<name>.dll on
   Windows) exists, dyn.loads it, then asks the Console for the module by
   name. The modules are linked into libjags.a and registered when rjags'
   own shared object loads (JAGS-D1), so this shared object holds no code.
   On Windows the same stub is also <JAGS_HOME>/<r_arch>/bin/libjags-5.dll,
   the file rjags' .onLoad checks for. */
const char zig_jags_module_stub[] = "zig-jags: JAGS module linked into libjags.a";

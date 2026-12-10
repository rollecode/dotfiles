// LD_PRELOAD shim: hold Nautilus' GApplication so it never quits when idle.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <gio/gio.h>

int g_application_run(GApplication *app, int argc, char **argv) {
  static int (*real)(GApplication *, int, char **);
  if (!real) {
    real = dlsym(RTLD_NEXT, "g_application_run");
  }

  g_application_hold(app);
  return real(app, argc, argv);
}

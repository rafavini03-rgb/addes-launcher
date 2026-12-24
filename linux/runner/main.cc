#include <dlfcn.h>

#include "my_application.h"

// O Flutter usa a libGLESv2, que alguns Linux enxutos nao trazem. Se faltar,
// carrega a copia que vai junto; depois disso, todos a encontram pelo nome.
static void carregar_gles() {
  if (dlopen("libGLESv2.so.2", RTLD_LAZY | RTLD_GLOBAL) != nullptr) return;
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe == nullptr) return;
  g_autofree gchar* dir = g_path_get_dirname(exe);
  g_autofree gchar* lib =
      g_build_filename(dir, "lib", "reserva", "libGLESv2.so.2", nullptr);
  dlopen(lib, RTLD_LAZY | RTLD_GLOBAL);
}

int main(int argc, char** argv) {
  carregar_gles();
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}

#include "my_application.h"

static void add_bundled_gtk_schemas() {
  g_autofree gchar* executable = g_file_read_link("/proc/self/exe", nullptr);
  if (executable == nullptr) return;
  g_autofree gchar* bundle = g_path_get_dirname(executable);
  g_autofree gchar* data_dir = g_build_filename(bundle, "data", nullptr);
  g_autofree gchar* schemas = g_build_filename(
      data_dir, "glib-2.0", "schemas", "gschemas.compiled", nullptr);
  if (!g_file_test(schemas, G_FILE_TEST_IS_REGULAR)) return;

  const gchar* data_dirs = g_getenv("XDG_DATA_DIRS");
  if (data_dirs == nullptr || *data_dirs == '\0') {
    data_dirs = "/usr/local/share:/usr/share";
  }
  g_auto(GStrv) directories = g_strsplit(data_dirs, ":", -1);
  if (g_strv_contains(directories, data_dir)) return;
  g_autofree gchar* updated = g_strjoin(":", data_dirs, data_dir, nullptr);
  g_setenv("XDG_DATA_DIRS", updated, TRUE);
}

int main(int argc, char** argv) {
  // GLib caches the XDG paths when GTK first uses them.
  add_bundled_gtk_schemas();
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}

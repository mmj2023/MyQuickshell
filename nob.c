#define NOB_IMPLEMENTATION
#include "nob.h"

#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define GPU_BUILD_DIR "tools/gpu-probe/build"
#define GPU_C_BINARY GPU_BUILD_DIR "/gpu-fdinfo-c"
#define GPU_HASKELL_BINARY GPU_BUILD_DIR "/gpu-fdinfo-haskell"
#define SYSTEM_STATS_BUILD_DIR "tools/system-stats/build"
#define SYSTEM_STATS_BINARY SYSTEM_STATS_BUILD_DIR "/system-stats-c"
#define NATIVE_INPUT_BUILD_DIR "NativeInput/build"
#define NATIVE_INPUT_PLUGIN NATIVE_INPUT_BUILD_DIR "/libmyquickshell_native_input.so"
#define NOTIFICATION_PID_BUILD_DIR "NotificationPid/build"
#define NOTIFICATION_PID_PLUGIN NOTIFICATION_PID_BUILD_DIR "/libmyquickshell_notification_pid.so"

static bool ensure_directories(const char *path) {
  char *copy = strdup(path);
  if (copy == NULL) {
    nob_log(NOB_ERROR, "out of memory");
    return false;
  }

  bool ok = true;
  for (char *p = copy + (copy[0] == '/'); *p != '\0'; p++) {
    if (*p != '/')
      continue;
    *p = '\0';
    if (copy[0] != '\0' && !nob_mkdir_if_not_exists(copy)) {
      ok = false;
      break;
    }
    *p = '/';
  }
  if (ok && !nob_mkdir_if_not_exists(copy))
    ok = false;
  free(copy);
  return ok;
}

static bool command_in_path(const char *command) {
  if (strchr(command, '/') != NULL)
    return access(command, X_OK) == 0;
  const char *path = getenv("PATH");
  if (path == NULL)
    return false;

  char *copy = strdup(path);
  if (copy == NULL)
    return false;
  bool found = false;
  char *save = NULL;
  for (char *directory = strtok_r(copy, ":", &save);
       directory != NULL;
       directory = strtok_r(NULL, ":", &save)) {
    const char *prefix = directory[0] == '\0' ? "." : directory;
    char candidate[PATH_MAX];
    int length = snprintf(candidate, sizeof(candidate), "%s/%s", prefix, command);
    if (length >= 0 && (size_t)length < sizeof(candidate)
        && access(candidate, X_OK) == 0) {
      found = true;
      break;
    }
  }
  free(copy);
  return found;
}

static bool build_c_collector(void) {
  const char *output = GPU_C_BINARY;
  const char *inputs[] = {"tools/gpu-probe/gpu_fdinfo.c", "nob.c", "nob.h"};
  int rebuild = nob_needs_rebuild(output, inputs, sizeof(inputs) / sizeof(inputs[0]));
  if (rebuild < 0)
    return false;
  if (rebuild == 0)
    return true;

  const char *compiler = getenv("CC");
  if (compiler == NULL || compiler[0] == '\0')
    compiler = "cc";
  Nob_Cmd command = {0};
  nob_cmd_append(&command, compiler, "-std=c11", "-O2", "-Wall", "-Wextra",
      "-Werror", "-o", output, "tools/gpu-probe/gpu_fdinfo.c");
  return nob_cmd_run(&command);
}

static bool build_system_stats_collector(void) {
  const char *output = SYSTEM_STATS_BINARY;
  const char *inputs[] = {"tools/system-stats/system_stats.c", "nob.c", "nob.h"};
  int rebuild = nob_needs_rebuild(output, inputs, sizeof(inputs) / sizeof(inputs[0]));
  if (rebuild < 0)
    return false;
  if (rebuild == 0)
    return true;

  const char *compiler = getenv("CC");
  if (compiler == NULL || compiler[0] == '\0')
    compiler = "cc";
  Nob_Cmd command = {0};
  nob_cmd_append(&command, compiler, "-std=c11", "-O2", "-Wall", "-Wextra",
      "-Werror", "-o", output, "tools/system-stats/system_stats.c");
  return nob_cmd_run(&command);
}

static bool build_native_input_plugin(void) {
  if (!command_in_path("pkg-config")) {
    nob_log(NOB_INFO,
        "pkg-config unavailable; skipping optional annotation input helper");
    return true;
  }

  const char *output = NATIVE_INPUT_PLUGIN;
  const char *inputs[] = {
      "tools/annotation-input/native_input_plugin.cpp",
      "tools/annotation-input/native_input_plugin.hpp",
      "nob.c",
      "nob.h"
  };
  int rebuild = nob_needs_rebuild(
      output, inputs, sizeof(inputs) / sizeof(inputs[0]));
  if (rebuild < 0)
    return false;
  if (rebuild == 0)
    return true;
  if (!ensure_directories(NATIVE_INPUT_BUILD_DIR))
    return false;

  const char *script =
      "set -eu; "
      "if ! pkg-config --exists Qt6Quick Qt6Qml; then "
      "echo 'Qt6 Quick/QML development files unavailable; skipping optional annotation input helper' >&2; "
      "exit 0; fi; "
      "if [ ! -x \"$(pkg-config --variable=libdir Qt6Core)/qt6/moc\" ]; then "
      "echo 'Qt6 moc unavailable; skipping optional annotation input helper' >&2; "
      "exit 0; fi; "
      "wayland_frame_support=''; "
      "wayland_frame_include=''; "
      "wayland_frame_cflags=''; "
      "wayland_frame_libs=''; "
      "if pkg-config --exists Qt6Gui Qt6WaylandClient wayland-client; then "
      "qt_gui_versioned_include=\"$(pkg-config --variable=includedir Qt6Gui)/QtGui/$(pkg-config --modversion Qt6Gui)/QtGui\"; "
      "if [ -f \"$qt_gui_versioned_include/qpa/qplatformnativeinterface.h\" ]; then "
      "wayland_frame_support='-DMYQUICKSHELL_HAVE_WAYLAND_FRAME_CALLBACK'; "
      "wayland_frame_include=\"-I$qt_gui_versioned_include\"; "
      "wayland_frame_cflags=\"$(pkg-config --cflags Qt6WaylandClient wayland-client)\"; "
      "wayland_frame_libs=\"$(pkg-config --libs Qt6WaylandClient wayland-client)\"; "
      "else echo 'Qt 6 QPA headers unavailable; live zoom frame barrier disabled' >&2; fi; "
      "else echo 'Qt 6 Wayland client development files unavailable; live zoom frame barrier disabled' >&2; fi; "
      "\"$(pkg-config --variable=libdir Qt6Core)/qt6/moc\" "
      "tools/annotation-input/native_input_plugin.hpp "
      "-o " NATIVE_INPUT_BUILD_DIR "/native_input_plugin.moc.cpp; "
      "c++ -std=c++17 -O2 -fPIC -shared -Wall -Wextra -Werror "
      "-Itools/annotation-input "
      "$(pkg-config --cflags Qt6Quick Qt6Qml Qt6Gui) "
      "$wayland_frame_include $wayland_frame_cflags $wayland_frame_support "
      "tools/annotation-input/native_input_plugin.cpp "
      NATIVE_INPUT_BUILD_DIR "/native_input_plugin.moc.cpp "
      "-o " NATIVE_INPUT_PLUGIN " "
      "$(pkg-config --libs Qt6Quick Qt6Qml Qt6Gui) $wayland_frame_libs";
  Nob_Cmd command = {0};
  nob_cmd_append(&command, "sh", "-c", script);
  return nob_cmd_run(&command);
}

static bool build_notification_pid_plugin(void) {
  if (!command_in_path("pkg-config")) {
    nob_log(NOB_INFO,
        "pkg-config unavailable; skipping optional notification sender-PID plugin");
    return true;
  }

  const char *output = NOTIFICATION_PID_PLUGIN;
  const char *inputs[] = {
      "tools/notification-server/notification_server.cpp",
      "tools/notification-server/notification_server.hpp",
      "NotificationPid/qmldir",
      "nob.c",
      "nob.h"
  };
  int rebuild = nob_needs_rebuild(output, inputs, sizeof(inputs) / sizeof(inputs[0]));
  if (rebuild < 0)
    return false;
  if (rebuild == 0)
    return true;
  if (!ensure_directories(NOTIFICATION_PID_BUILD_DIR))
    return false;

  const char *script =
      "set -eu; "
      "if ! pkg-config --exists Qt6Qml Qt6Gui Qt6DBus; then "
      "echo 'Qt6 QML/DBus development files unavailable; skipping optional notification sender-PID plugin' >&2; "
      "exit 0; fi; "
      "moc=\"$(pkg-config --variable=libdir Qt6Core)/qt6/moc\"; "
      "if [ ! -x \"$moc\" ]; then "
      "echo 'Qt6 moc unavailable; skipping optional notification sender-PID plugin' >&2; "
      "exit 0; fi; "
      "\"$moc\" tools/notification-server/notification_server.hpp "
      "-o " NOTIFICATION_PID_BUILD_DIR "/notification_server.moc.cpp; "
      "c++ -std=c++17 -O2 -fPIC -shared -Wall -Wextra -Werror "
      "$(pkg-config --cflags Qt6Qml Qt6Gui Qt6DBus) "
      "tools/notification-server/notification_server.cpp "
      NOTIFICATION_PID_BUILD_DIR "/notification_server.moc.cpp "
      "-o " NOTIFICATION_PID_PLUGIN " "
      "$(pkg-config --libs Qt6Qml Qt6Gui Qt6DBus)";
  Nob_Cmd command = {0};
  nob_cmd_append(&command, "sh", "-c", script);
  return nob_cmd_run(&command);
}

static bool build_haskell_collector(void) {
  if (!command_in_path("ghc")) {
    nob_log(NOB_INFO, "GHC unavailable; skipping optional Haskell fallback");
    return true;
  }

  const char *output = GPU_HASKELL_BINARY;
  const char *inputs[] = {"tools/gpu-probe/GpuFdinfo.hs", "nob.c", "nob.h"};
  int rebuild = nob_needs_rebuild(output, inputs, sizeof(inputs) / sizeof(inputs[0]));
  if (rebuild < 0)
    return false;
  if (rebuild == 0)
    return true;
  if (!ensure_directories(GPU_BUILD_DIR "/ghc"))
    return false;

  Nob_Cmd command = {0};
  nob_cmd_append(&command, "ghc", "-O2", "-Wall", "-Werror",
      "-outputdir", GPU_BUILD_DIR "/ghc",
      "-o", output, "tools/gpu-probe/GpuFdinfo.hs");
  return nob_cmd_run(&command);
}

static bool build_helpers(void) {
  return ensure_directories(GPU_BUILD_DIR)
      && build_c_collector()
      && ensure_directories(SYSTEM_STATS_BUILD_DIR)
      && build_system_stats_collector()
      && build_native_input_plugin()
      && build_notification_pid_plugin()
      && build_haskell_collector();
}

static bool install_desktop_entry(void) {
  const char *data_home = getenv("XDG_DATA_HOME");
  if (data_home == NULL || data_home[0] == '\0') {
    const char *home = getenv("HOME");
    if (home == NULL || home[0] == '\0') {
      nob_log(NOB_ERROR, "neither XDG_DATA_HOME nor HOME is set");
      return false;
    }
    data_home = nob_temp_sprintf("%s/.local/share", home);
  }

  const char *applications = nob_temp_sprintf("%s/applications", data_home);
  const char *desktop_path = nob_temp_sprintf("%s/com.myquickshell.shell.desktop", applications);
  if (!ensure_directories(applications))
    return false;

  const char *cwd = nob_get_current_dir_temp();
  const char *contents = nob_temp_sprintf(
      "[Desktop Entry]\n"
      "Version=1.0\n"
      "Type=Application\n"
      "Name=MyQuickshell\n"
      "Comment=Wayland desktop shell\n"
      "Exec=quickshell -p \"%s\"\n"
      "Path=%s\n"
      "Terminal=false\n"
      "NoDisplay=true\n"
      "DBusActivatable=false\n",
      cwd, cwd);
  return nob_write_entire_file(desktop_path, contents, strlen(contents));
}

static bool run_shell(bool detached) {
  if (!build_helpers() || !install_desktop_entry())
    return false;

  const char *quickshell = getenv("QS");
  if (quickshell == NULL || quickshell[0] == '\0')
    quickshell = "quickshell";
  Nob_Cmd command = {0};
  if (detached)
    nob_cmd_append(&command, quickshell, "-p", ".", "-d");
  else
    nob_cmd_append(&command, quickshell, "-p", ".");
  return nob_cmd_run(&command);
}

static bool stop_shell(void) {
  if (!ensure_directories("build"))
    return false;
  const char *instances_path = "build/quickshell-instances.json";
  Nob_Cmd list = {0};
  nob_cmd_append(&list, "qs", "list", "--json", "--path", ".");
  if (!nob_cmd_run(&list, .stdout_path = instances_path))
    return false;

  FILE *file = fopen(instances_path, "r");
  if (file == NULL) {
    nob_log(NOB_ERROR, "could not read %s: %s", instances_path, strerror(errno));
    return false;
  }
  char line[512];
  bool ok = true;
  size_t stopped = 0;
  while (fgets(line, sizeof(line), file) != NULL) {
    for (char *pid_field = line;
         (pid_field = strstr(pid_field, "\"pid\"")) != NULL;
         pid_field += 5) {
      char *colon = strchr(pid_field, ':');
      if (colon == NULL)
        continue;
      char *end = NULL;
      long pid = strtol(colon + 1, &end, 10);
      if (end == colon + 1 || pid <= 0)
        continue;
      Nob_Cmd kill = {0};
      nob_cmd_append(&kill, "qs", "kill", nob_temp_sprintf("%ld", pid));
      if (!nob_cmd_run(&kill)) {
        ok = false;
        break;
      }
      stopped++;
    }
    if (!ok)
      break;
  }
  fclose(file);
  if (ok && stopped == 0)
    nob_log(NOB_INFO, "no MyQuickshell instance is running");
  return ok;
}

static bool collect_qml(Nob_Walk_Entry entry) {
  Nob_File_Paths *files = entry.data;
  if (entry.type == NOB_FILE_DIRECTORY
      && (strcmp(entry.path, ".git") == 0 || strcmp(entry.path, "./.git") == 0)) {
    *entry.action = NOB_WALK_SKIP;
    return true;
  }
  if (entry.type != NOB_FILE_REGULAR)
    return true;
  const char *name = nob_path_name(entry.path);
  size_t length = strlen(name);
  if (length < 4 || strcmp(name + length - 4, ".qml") != 0)
    return true;
  nob_da_append(files, nob_temp_strdup(entry.path));
  return true;
}

static bool lint_qml(void) {
  if (!build_native_input_plugin() || !build_notification_pid_plugin())
    return false;
  Nob_File_Paths files = {0};
  if (!nob_walk_dir(".", collect_qml, .data = &files))
    return false;
  Nob_Cmd command = {0};
  nob_cmd_append(&command, "qmllint", "-I", ".");
  for (size_t i = 0; i < files.count; i++)
    nob_cmd_append(&command, files.items[i]);
  return nob_cmd_run(&command);
}

static bool run_benchmark(void) {
  Nob_Cmd command = {0};
  nob_cmd_append(&command, "python3", "tools/gpu-probe/benchmark.py");
  return nob_cmd_run(&command);
}

static bool run_system_stats_benchmark(void) {
  Nob_Cmd command = {0};
  nob_cmd_append(&command, "python3", "tools/system-stats/benchmark.py");
  return nob_cmd_run(&command);
}

static void print_usage(const char *program) {
  nob_log(NOB_INFO, "usage: %s [build|run|run-detach|stop|lint|install-desktop|gpu-probe-benchmark|system-stats-benchmark]", program);
}

int main(int argc, char **argv) {
  NOB_GO_REBUILD_URSELF_PLUS(argc, argv, "nob.h");
  const char *target = argc > 1 ? argv[1] : "build";

  if (strcmp(target, "build") == 0)
    return build_helpers() ? 0 : 1;
  if (strcmp(target, "run") == 0)
    return run_shell(false) ? 0 : 1;
  if (strcmp(target, "run-detach") == 0)
    return run_shell(true) ? 0 : 1;
  if (strcmp(target, "stop") == 0)
    return stop_shell() ? 0 : 1;
  if (strcmp(target, "lint") == 0)
    return lint_qml() ? 0 : 1;
  if (strcmp(target, "install-desktop") == 0)
    return install_desktop_entry() ? 0 : 1;
  if (strcmp(target, "gpu-probe-benchmark") == 0)
    return run_benchmark() ? 0 : 1;
  if (strcmp(target, "system-stats-benchmark") == 0)
    return run_system_stats_benchmark() ? 0 : 1;

  print_usage(argv[0]);
  return 2;
}

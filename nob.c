#define _POSIX_C_SOURCE 200809L
#define NOB_IMPLEMENTATION
#include "nob.h"

#include <errno.h>
#include <limits.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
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
#define GHOSTTY_TEST_BUILD_DIR "tests/ghostty-vt/build"
#define GHOSTTY_TEST_SOURCE_DIR GHOSTTY_TEST_BUILD_DIR "/libghostty-vt-1.0.0"
#define GHOSTTY_TEST_DEPS_DIR GHOSTTY_TEST_BUILD_DIR "/libghostty-vt-1.0.0-deps"
#define GHOSTTY_TEST_PLUGIN GHOSTTY_TEST_BUILD_DIR "/qml/MyQuickshell/GhosttyTerminal/libmyqs_ghostty_terminal.so"
#define GHOSTTY_MODULE_DIR "Modules/Terminal"
#define GHOSTTY_MODULE_PLUGIN GHOSTTY_MODULE_DIR "/libmyqs_ghostty_terminal.so"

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

static bool test_ghostty_vt(void);

static bool build_ghostty_terminal_module(void) {
  if (!nob_file_exists(GHOSTTY_TEST_PLUGIN)) {
    nob_log(NOB_INFO,
        "building optional libghostty-vt terminal module");
    if (!test_ghostty_vt()) {
      nob_log(NOB_INFO,
          "libghostty-vt unavailable; optional terminal module skipped");
      return true;
    }
  }
  return ensure_directories(GHOSTTY_MODULE_DIR)
      && nob_copy_file(GHOSTTY_TEST_PLUGIN, GHOSTTY_MODULE_PLUGIN);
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
      && build_ghostty_terminal_module()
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

  const char *repository_directory = nob_get_current_dir_temp();
  const char *qml_import_directory = nob_temp_sprintf(
      "%s/%s/qml", repository_directory, GHOSTTY_TEST_BUILD_DIR);
  const char *ghostty_library_directory = nob_temp_sprintf(
      "%s/%s/install/lib", repository_directory, GHOSTTY_TEST_BUILD_DIR);
  if (nob_file_exists(qml_import_directory)
      && nob_file_exists(ghostty_library_directory)) {
    const char *existing_qml_path = getenv("QML2_IMPORT_PATH");
    const char *existing_library_path = getenv("LD_LIBRARY_PATH");
    const char *qml_path = existing_qml_path == NULL || existing_qml_path[0] == '\0'
        ? qml_import_directory
        : nob_temp_sprintf("%s:%s", qml_import_directory, existing_qml_path);
    const char *library_path = existing_library_path == NULL
        || existing_library_path[0] == '\0'
        ? ghostty_library_directory
        : nob_temp_sprintf("%s:%s", ghostty_library_directory,
            existing_library_path);
    setenv("QML2_IMPORT_PATH", qml_path, 1);
    setenv("LD_LIBRARY_PATH", library_path, 1);
  }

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

static bool append_unique_pid(long **pids, size_t *count, size_t *capacity,
                              long pid) {
  for (size_t i = 0; i < *count; i++) {
    if ((*pids)[i] == pid)
      return true;
  }
  if (*count == *capacity) {
    size_t next_capacity = *capacity == 0 ? 4 : *capacity * 2;
    long *next = realloc(*pids, next_capacity * sizeof(**pids));
    if (next == NULL) {
      nob_log(NOB_ERROR, "out of memory while reading Quickshell instances");
      return false;
    }
    *pids = next;
    *capacity = next_capacity;
  }
  (*pids)[(*count)++] = pid;
  return true;
}

static bool read_instance_pids(FILE *file, long **pids, size_t *count) {
  size_t capacity = 0;
  char line[4096];
  while (fgets(line, sizeof(line), file) != NULL) {
    for (char *field = line;
         (field = strstr(field, "\"pid\"")) != NULL;
         field += 5) {
      char *colon = strchr(field + 5, ':');
      if (colon == NULL)
        continue;
      char *value = colon + 1;
      while (*value == ' ' || *value == '\t')
        value++;
      if (*value == '"')
        value++;
      if (*value < '0' || *value > '9')
        continue;

      errno = 0;
      char *end = NULL;
      long pid = strtol(value, &end, 10);
      if (errno == ERANGE || end == value || pid <= 0)
        continue;
      if (!append_unique_pid(pids, count, &capacity, pid))
        return false;
    }
  }
  return !ferror(file);
}

static bool wait_for_process_exit(long pid) {
  const struct timespec delay = {.tv_sec = 0, .tv_nsec = 50000000};
  for (int attempt = 0; attempt < 100; attempt++) {
    if (kill((pid_t)pid, 0) != 0 && errno == ESRCH)
      return true;
    nanosleep(&delay, NULL);
  }
  return kill((pid_t)pid, 0) != 0 && errno == ESRCH;
}

static bool stop_shell(void) {
  if (!ensure_directories("build"))
    return false;

  Nob_Cmd stop_terminal_runtime = {0};
  nob_cmd_append(&stop_terminal_runtime, "python3",
      "Services/TerminalSessionRuntime.py", "stop");
  if (!nob_cmd_run(&stop_terminal_runtime))
    nob_log(NOB_INFO,
        "warning: terminal session runtime shutdown was unavailable; stopping shell anyway");

  char instances_path[] = "build/quickshell-instances-XXXXXX";
  int instances_fd = mkstemp(instances_path);
  if (instances_fd < 0) {
    nob_log(NOB_ERROR, "could not create temporary instance list: %s",
        strerror(errno));
    return false;
  }
  close(instances_fd);

  Nob_Cmd list = {0};
  nob_cmd_append(&list, "qs", "list", "--json", "--path", ".");
  if (!nob_cmd_run(&list, .stdout_path = instances_path)) {
    unlink(instances_path);
    return false;
  }

  FILE *file = fopen(instances_path, "r");
  int open_error = errno;
  unlink(instances_path);
  if (file == NULL) {
    nob_log(NOB_ERROR, "could not read %s: %s", instances_path,
        strerror(open_error));
    return false;
  }
  long *pids = NULL;
  size_t count = 0;
  bool ok = read_instance_pids(file, &pids, &count);
  fclose(file);
  if (!ok) {
    free(pids);
    nob_log(NOB_ERROR, "could not parse Quickshell instance list");
    return false;
  }
  if (count == 0) {
    nob_log(NOB_INFO, "no MyQuickshell instance is running");
    free(pids);
    return true;
  }

  Nob_Cmd restore_launcher = {0};
  nob_cmd_append(&restore_launcher, "qs", "-p", ".", "ipc", "call",
      "launcher", "prepareForShutdown");
  if (!nob_cmd_run(&restore_launcher))
    nob_log(NOB_INFO,
        "warning: launcher shutdown cleanup was unavailable; stopping shell anyway");

  Nob_Cmd restore_screenshot_shortcuts = {0};
  nob_cmd_append(&restore_screenshot_shortcuts, "qs", "-p", ".", "ipc",
      "call", "screenshot", "prepareForShutdown");
  if (!nob_cmd_run(&restore_screenshot_shortcuts))
    nob_log(NOB_INFO,
        "warning: screenshot shortcut cleanup was unavailable; stopping shell anyway");

  for (size_t i = 0; i < count; i++) {
    Nob_Cmd kill_command = {0};
    nob_cmd_append(&kill_command, "qs", "kill", "--pid",
        nob_temp_sprintf("%ld", pids[i]));
    if (!nob_cmd_run(&kill_command)) {
      nob_log(NOB_ERROR, "failed to stop MyQuickshell instance (PID %ld)",
          pids[i]);
      ok = false;
      continue;
    }
    if (!wait_for_process_exit(pids[i])) {
      nob_log(NOB_ERROR, "MyQuickshell instance (PID %ld) did not exit", pids[i]);
      ok = false;
      continue;
    }
    nob_log(NOB_INFO, "stopped MyQuickshell instance (PID %ld)", pids[i]);
  }
  free(pids);
  return ok;
}

static bool log_shell(int argc, char **argv) {
  Nob_Cmd command = {0};
  nob_cmd_append(&command, "qs", "log");
  bool has_path = false;
  bool has_id = false;
  bool has_follow = false;
  bool show_help = false;
  const char *instance_id = NULL;

  for (int i = 2; i < argc; i++) {
    const char *argument = argv[i];
    nob_cmd_append(&command, argument);
    if (strcmp(argument, "-p") == 0 || strcmp(argument, "--path") == 0) {
      has_path = true;
      if (i + 1 < argc)
        nob_cmd_append(&command, argv[++i]);
    } else if (strcmp(argument, "-i") == 0
        || strcmp(argument, "--id") == 0) {
      has_id = true;
      if (i + 1 < argc) {
        instance_id = argv[++i];
        nob_cmd_append(&command, instance_id);
      }
    } else if (strcmp(argument, "-f") == 0
        || strcmp(argument, "--follow") == 0) {
      has_follow = true;
    } else if (strcmp(argument, "--help") == 0
        || strcmp(argument, "-h") == 0) {
      show_help = true;
    }
  }

  if (!has_path)
    nob_cmd_append(&command, "--path", ".");
  if (!has_follow && !show_help)
    nob_cmd_append(&command, "--follow");

  if (!show_help && !has_id) {
    nob_log(NOB_INFO,
        "MyQuickshell instance IDs (select one with ./myqs_nob log -i <id>):");
    Nob_Cmd list = {0};
    nob_cmd_append(&list, "qs", "list", "--json", "--path", ".");
    if (!nob_cmd_run(&list))
      return false;
  } else if (instance_id != NULL) {
    nob_log(NOB_INFO, "following Quickshell logs for instance ID %s",
        instance_id);
  }

  return nob_cmd_run(&command);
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

static bool test_terminal_runtime(void) {
  if (!command_in_path("python3")) {
    nob_log(NOB_ERROR, "Python 3 is required for the terminal runtime tests");
    return false;
  }
  Nob_Cmd command = {0};
  nob_cmd_append(&command, "python3", "-m", "unittest", "discover",
      "-s", "tests/terminal-session-runtime", "-p", "test_*.py", "-v");
  return nob_cmd_run(&command);
}

static bool run_in_directory(const char *directory, Nob_Cmd *command) {
  const char *original_directory = nob_get_current_dir_temp();
  if (original_directory == NULL || !nob_set_current_dir(directory))
    return false;

  bool command_ok = nob_cmd_run(command);
  bool restore_ok = nob_set_current_dir(original_directory);
  return command_ok && restore_ok;
}

static bool download_ghostty_archive(const char *filename, const char *url) {
  if (nob_file_exists(nob_temp_sprintf("%s/%s", GHOSTTY_TEST_BUILD_DIR,
          filename))) {
    return true;
  }

  Nob_Cmd download = {0};
  nob_cmd_append(&download, "curl", "--fail", "--location", "--silent",
      "--show-error", "--output", filename, url);
  return run_in_directory(GHOSTTY_TEST_BUILD_DIR, &download);
}

static bool test_ghostty_vt(void) {
  if (!command_in_path("zig")) {
    nob_log(NOB_ERROR, "Zig 0.17.x is required for the libghostty-vt integration test");
    return false;
  }
  if (!command_in_path("curl") || !command_in_path("tar")
      || !command_in_path("sha256sum") || !command_in_path("pkg-config")
      || !command_in_path("c++")) {
    nob_log(NOB_ERROR,
        "curl, tar, sha256sum, pkg-config, and c++ are required for the libghostty-vt integration test");
    return false;
  }
  if (!ensure_directories(GHOSTTY_TEST_BUILD_DIR))
    return false;

  const char *source_archive = "libghostty-vt-1.0.0.tar.gz";
  const char *deps_archive = "libghostty-vt-1.0.0-deps.tar.gz";
  if (!download_ghostty_archive(source_archive,
          "https://release.files.ghostty.org/libghostty-vt/1.0.0/libghostty-vt-1.0.0.tar.gz")
      || !download_ghostty_archive(deps_archive,
          "https://release.files.ghostty.org/libghostty-vt/1.0.0/libghostty-vt-1.0.0-deps.tar.gz")) {
    return false;
  }

  const char *checksums_path =
      GHOSTTY_TEST_BUILD_DIR "/SHA256SUMS";
  FILE *checksums = fopen(checksums_path, "w");
  if (checksums == NULL) {
    nob_log(NOB_ERROR, "could not write libghostty-vt checksum file: %s",
        strerror(errno));
    return false;
  }
  bool checksums_ok =
      fprintf(checksums,
          "4a6ef758be721923e1969e7b81b443dcc92d8dd3fb5a39600c03a8817a753676  %s\n"
          "4d5ea5e448e4c7ea8fb55ccbaa8668f2a97d44f438cee831e2b7ecd162d85c29  %s\n",
          source_archive, deps_archive) > 0;
  if (fclose(checksums) != 0)
    checksums_ok = false;
  if (!checksums_ok) {
    nob_log(NOB_ERROR, "could not finish writing libghostty-vt checksum file");
    return false;
  }

  Nob_Cmd verify = {0};
  nob_cmd_append(&verify, "sha256sum", "--check", "SHA256SUMS");
  if (!run_in_directory(GHOSTTY_TEST_BUILD_DIR, &verify)) {
    nob_log(NOB_ERROR, "libghostty-vt archive checksum verification failed");
    return false;
  }

  if (!nob_file_exists(GHOSTTY_TEST_SOURCE_DIR "/LIB_VERSION")) {
    Nob_Cmd extract_source = {0};
    nob_cmd_append(&extract_source, "tar", "-xzf", source_archive);
    if (!run_in_directory(GHOSTTY_TEST_BUILD_DIR, &extract_source))
      return false;
  }
  if (!nob_file_exists(GHOSTTY_TEST_DEPS_DIR)) {
    Nob_Cmd extract_deps = {0};
    nob_cmd_append(&extract_deps, "tar", "-xzf", deps_archive);
    if (!run_in_directory(GHOSTTY_TEST_BUILD_DIR, &extract_deps))
      return false;
  }

  const char *repository_directory = nob_get_current_dir_temp();
  const char *install_directory = nob_temp_sprintf(
      "%s/%s/install", repository_directory, GHOSTTY_TEST_BUILD_DIR);
  const char *zig_cache_directory = nob_temp_sprintf(
      "%s/%s/zig-cache", repository_directory, GHOSTTY_TEST_BUILD_DIR);
  if (!ensure_directories(zig_cache_directory)) {
    return false;
  }
  if (setenv("ZIG_GLOBAL_CACHE_DIR", zig_cache_directory, 1) != 0) {
    nob_log(NOB_ERROR, "could not set Zig cache directory: %s", strerror(errno));
    return false;
  }

  Nob_Cmd build_library = {0};
  nob_cmd_append(&build_library, "zig", "build", "--prefix",
      install_directory, "--system", "../libghostty-vt-1.0.0-deps",
      "-Doptimize=ReleaseFast", "-Dcpu=baseline");
  if (!run_in_directory(GHOSTTY_TEST_SOURCE_DIR, &build_library))
    return false;

  const char *qml_module_directory =
      GHOSTTY_TEST_BUILD_DIR "/qml/MyQuickshell/GhosttyTerminal";
  if (!ensure_directories(qml_module_directory)
      || !nob_copy_file("tests/ghostty-vt/qmldir",
          nob_temp_sprintf("%s/qmldir", qml_module_directory))) {
    return false;
  }

  const char *script =
      "set -eu; "
      "if ! pkg-config --exists Qt6Core Qt6Qml Qt6Quick Qt6Network; then "
      "echo 'Qt 6 Core/QML/Quick/Network development files are required for this test' >&2; "
      "exit 1; fi; "
      "moc=\"$(pkg-config --variable=libdir Qt6Core)/qt6/moc\"; "
      "if [ ! -x \"$moc\" ]; then "
      "echo 'Qt 6 moc is unavailable' >&2; exit 1; fi; "
      "\"$moc\" $(pkg-config --cflags Qt6Core Qt6Qml Qt6Quick Qt6Network) -I\"$3/include\" "
      "\"$5/ghostty_terminal.hpp\" -o \"$2/ghostty_terminal.moc.cpp\"; "
      "\"$moc\" $(pkg-config --cflags Qt6Core Qt6Qml Qt6Quick Qt6Network) "
      "\"$1/qml_smoke.cpp\" -o \"$2/qml_smoke.moc\"; "
      "c++ -std=c++17 -O2 -fPIC -shared -Wall -Wextra -Werror "
      "$(pkg-config --cflags Qt6Core Qt6Qml Qt6Quick Qt6Network) -I\"$3/include\" "
      "\"$5/ghostty_terminal.cpp\" \"$2/ghostty_terminal.moc.cpp\" "
      "-o \"$2/qml/MyQuickshell/GhosttyTerminal/libmyqs_ghostty_terminal.so\" "
      "-L\"$3/lib\" -Wl,-rpath,\"$3/lib\" -lghostty-vt "
      "$(pkg-config --libs Qt6Core Qt6Qml Qt6Quick Qt6Network); "
      "c++ -std=c++17 -O2 -fPIC -Wall -Wextra -Werror "
      "$(pkg-config --cflags Qt6Core Qt6Qml Qt6Quick Qt6Network) -I\"$2\" -I\"$3/include\" "
      "\"$1/qml_smoke.cpp\" -o \"$2/ghostty_qml_smoke\" "
      "-L\"$3/lib\" -Wl,-rpath,\"$3/lib\" -lghostty-vt "
      "$(pkg-config --libs Qt6Core Qt6Qml Qt6Quick Qt6Network); "
      "QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software "
      "\"$2/ghostty_qml_smoke\" \"$2/qml\" \"$4\"";
  Nob_Cmd compile_and_test = {0};
  nob_cmd_append(&compile_and_test, "sh", "-c", script,
      "myqs-ghostty-vt-test", "tests/ghostty-vt", GHOSTTY_TEST_BUILD_DIR,
      install_directory, "Services/TerminalSessionRuntime.py",
      GHOSTTY_MODULE_DIR);
  if (!nob_cmd_run(&compile_and_test))
    return false;

  return build_ghostty_terminal_module();
}

static bool toggle_lock_preview(void) {
  Nob_Cmd command = {0};
  nob_cmd_append(&command, "qs", "-p", ".", "ipc", "call", "lock", "togglePreview");
  return nob_cmd_run(&command);
}

static void print_usage(const char *program) {
  nob_log(NOB_INFO, "usage: %s [build|run|run-detach|stop|log [qs log options]|lint|install-desktop|gpu-probe-benchmark|system-stats-benchmark|test-terminal-runtime|test-ghostty-vt|completions [bash|zsh|fish]|--debug lock-preview|help]", program);
}

static void print_help(const char *program) {
  printf("Usage: %s [command] [options]\n", program);
  printf("Commands (default: build):\n");
  printf("  build                   Build native helper binaries and QML plugins\n");
  printf("  run                     Build helpers and run Quickshell in foreground\n");
  printf("  run-detach              Build helpers and run Quickshell detached\n");
  printf("  stop                    Stop running Quickshell instance\n");
  printf("  log [options]           Show Quickshell logs (passes options to qs log)\n");
  printf("  lint                    Run qmllint on all QML files\n");
  printf("  install-desktop         Install desktop entry for MyQuickshell\n");
  printf("  gpu-probe-benchmark     Run GPU probe benchmark\n");
  printf("  system-stats-benchmark  Run system stats benchmark\n");
  printf("  test-terminal-runtime   Run persistent terminal runtime tests\n");
  printf("  test-ghostty-vt         Build and run the libghostty-vt QML integration smoke test\n");
  printf("  completions [shell]     Print shell completions (bash, zsh, fish; default: bash)\n");
  printf("\nDebug commands:\n");
  printf("  --debug lock-preview    Toggle a non-locking lock-screen preview\n");
  printf("  help, -h, --help        Show this help message\n");
}

static int write_bash_completions(FILE *out) {
  return fprintf(out,
    "_myqs_nob_completions() {\n"
    "  local cur prev\n"
    "  cur=\"${COMP_WORDS[COMP_CWORD]}\"\n"
    "  prev=\"${COMP_WORDS[COMP_CWORD-1]}\"\n"
    "  if [[ $COMP_CWORD -eq 1 ]]; then\n"
    "    COMPREPLY=( $(compgen -W \"build run run-detach stop log lint install-desktop gpu-probe-benchmark system-stats-benchmark test-terminal-runtime test-ghostty-vt completions --debug help -h --help\" -- \"$cur\") )\n"
    "    return 0\n"
    "  elif [[ $COMP_CWORD -eq 2 && $prev == --debug ]]; then\n"
    "    COMPREPLY=( $(compgen -W \"lock-preview help\" -- \"$cur\") )\n"
    "    return 0\n"
    "  fi\n"
    "  case \"$prev\" in\n"
    "    log)\n"
    "      COMPREPLY=( $(compgen -W \"-p --path -i --id -f --follow -h --help\" -- \"$cur\") )\n"
    "      ;;\n"
    "    completions)\n"
    "      COMPREPLY=( $(compgen -W \"bash zsh fish\" -- \"$cur\") )\n"
    "      ;;\n"
    "  esac\n"
    "}\n"
    "complete -F _myqs_nob_completions myqs_nob ./myqs_nob\n"
  );
}

static void ensure_bash_completions_installed(void) {
  const char *home = getenv("HOME");
  if (!home || home[0] == '\0')
    return;
  const char *comp_dir = nob_temp_sprintf("%s/.local/share/bash-completion/completions", home);
  const char *comp_path = nob_temp_sprintf("%s/myqs_nob", comp_dir);
  if (nob_file_exists(comp_path))
    return;
  if (!nob_mkdir_if_not_exists(nob_temp_sprintf("%s/.local", home)) ||
      !nob_mkdir_if_not_exists(nob_temp_sprintf("%s/.local/share", home)) ||
      !nob_mkdir_if_not_exists(nob_temp_sprintf("%s/.local/share/bash-completion", home)) ||
      !nob_mkdir_if_not_exists(comp_dir)) {
    return;
  }
  FILE *f = fopen(comp_path, "w");
  if (!f)
    return;
  write_bash_completions(f);
  fclose(f);
}

static int print_completions(int argc, char **argv) {
  const char *shell = argc > 2 ? argv[2] : "bash";
  if (strcmp(shell, "bash") == 0) {
    write_bash_completions(stdout);
    return 0;
  }
  if (strcmp(shell, "zsh") == 0) {
    printf(
      "#compdef myqs_nob ./myqs_nob\n"
      "_myqs_nob() {\n"
      "  local -a commands\n"
      "  commands=(\n"
      "    'build:Build native helper binaries and QML plugins'\n"
      "    'run:Build helpers and run Quickshell in foreground'\n"
      "    'run-detach:Build helpers and run Quickshell detached'\n"
      "    'stop:Stop running Quickshell instance'\n"
      "    'log:Show Quickshell logs'\n"
      "    'lint:Run qmllint on all QML files'\n"
      "    'install-desktop:Install desktop entry for MyQuickshell'\n"
      "    'gpu-probe-benchmark:Run GPU probe benchmark'\n"
      "    'system-stats-benchmark:Run system stats benchmark'\n"
      "    'test-terminal-runtime:Run persistent terminal runtime tests'\n"
      "    'test-ghostty-vt:Build and run the libghostty-vt QML integration smoke test'\n"
      "    'completions:Print shell completions'\n"
      "    'help:Show help message'\n"
      "  )\n"
      "  if (( CURRENT == 2 )); then\n"
      "    _describe 'command' commands\n"
      "  elif [[ ${words[2]} == --debug && CURRENT == 3 ]]; then\n"
      "    _values 'debug command' 'lock-preview:Toggle a non-locking lock-screen preview' 'help:Show debug help'\n"
      "  elif [[ ${words[2]} == log ]]; then\n"
      "    _arguments '-p[Config path]' '--path[Config path]' '-i[Instance id]' '--id[Instance id]' '-f[Follow log]' '--follow[Follow log]' '-h[Help]' '--help[Help]'\n"
      "  elif [[ ${words[2]} == completions ]]; then\n"
      "    _values 'shell' bash zsh fish\n"
      "  fi\n"
      "}\n"
      "compdef _myqs_nob myqs_nob ./myqs_nob\n"
    );
    return 0;
  }
  if (strcmp(shell, "fish") == 0) {
    printf(
      "complete -c myqs_nob -f\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'build' -d 'Build native helper binaries and QML plugins'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'run' -d 'Build helpers and run Quickshell in foreground'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'run-detach' -d 'Build helpers and run Quickshell detached'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'stop' -d 'Stop running Quickshell instance'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'log' -d 'Show Quickshell logs'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'lint' -d 'Run qmllint on all QML files'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'install-desktop' -d 'Install desktop entry'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'gpu-probe-benchmark' -d 'Run GPU probe benchmark'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'system-stats-benchmark' -d 'Run system stats benchmark'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'test-terminal-runtime' -d 'Run persistent terminal runtime tests'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'test-ghostty-vt' -d 'Build and run the libghostty-vt QML integration smoke test'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'completions' -d 'Print shell completions'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -a 'help' -d 'Show help message'\n"
      "complete -c myqs_nob -n '__fish_use_subcommand' -l debug -d 'Run a debug command'\n"
      "complete -c myqs_nob -n '__fish_seen_subcommand_from --debug' -a 'lock-preview' -d 'Toggle a non-locking lock-screen preview'\n"
      "complete -c myqs_nob -n '__fish_seen_subcommand_from log' -s p -l path -d 'Config path'\n"
      "complete -c myqs_nob -n '__fish_seen_subcommand_from log' -s i -l id -d 'Instance id'\n"
      "complete -c myqs_nob -n '__fish_seen_subcommand_from log' -s f -l follow -d 'Follow log'\n"
      "complete -c myqs_nob -n '__fish_seen_subcommand_from log' -s h -l help -d 'Help'\n"
      "complete -c myqs_nob -n '__fish_seen_subcommand_from completions' -a 'bash zsh fish'\n"
    );
    return 0;
  }
  nob_log(NOB_ERROR, "Unknown shell '%s'. Supported: bash, zsh, fish", shell);
  return 2;
}

int main(int argc, char **argv) {
  NOB_GO_REBUILD_URSELF_PLUS(argc, argv, "nob.h");
  ensure_bash_completions_installed();
  const char *target = argc > 1 ? argv[1] : "build";
  if (strcmp(target, "--debug") == 0) {
    if (argc < 3 || strcmp(argv[2], "help") == 0
        || strcmp(argv[2], "-h") == 0 || strcmp(argv[2], "--help") == 0) {
      printf("Usage: %s --debug <command>\n\n", argv[0]);
      printf("Debug commands:\n");
      printf("  lock-preview    Toggle a non-locking lock-screen preview\n");
      return 0;
    }
    if (strcmp(argv[2], "lock-preview") == 0)
      return toggle_lock_preview() ? 0 : 1;
    print_usage(argv[0]);
    return 2;
  }

  if (strcmp(target, "help") == 0 || strcmp(target, "-h") == 0 || strcmp(target, "--help") == 0) {
    print_help(argv[0]);
    return 0;
  }
  if (strcmp(target, "completions") == 0)
    return print_completions(argc, argv);

  if (strcmp(target, "build") == 0)
    return build_helpers() ? 0 : 1;
  if (strcmp(target, "run") == 0)
    return run_shell(false) ? 0 : 1;
  if (strcmp(target, "run-detach") == 0)
    return run_shell(true) ? 0 : 1;
  if (strcmp(target, "stop") == 0)
    return stop_shell() ? 0 : 1;
  if (strcmp(target, "log") == 0)
    return log_shell(argc, argv) ? 0 : 1;
  if (strcmp(target, "lint") == 0)
    return lint_qml() ? 0 : 1;
  if (strcmp(target, "install-desktop") == 0)
    return install_desktop_entry() ? 0 : 1;
  if (strcmp(target, "gpu-probe-benchmark") == 0)
    return run_benchmark() ? 0 : 1;
  if (strcmp(target, "system-stats-benchmark") == 0)
    return run_system_stats_benchmark() ? 0 : 1;
  if (strcmp(target, "test-terminal-runtime") == 0)
    return test_terminal_runtime() ? 0 : 1;
  if (strcmp(target, "test-ghostty-vt") == 0)
    return test_ghostty_vt() ? 0 : 1;

  print_usage(argv[0]);
  return 2;
}

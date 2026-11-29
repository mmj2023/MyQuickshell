#define _POSIX_C_SOURCE 200809L

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <unistd.h>

typedef struct {
  char **items;
  size_t length;
  size_t capacity;
} StringList;

static bool join_path(char *destination, size_t capacity, const char *root,
                      const char *suffix) {
  size_t root_length = strlen(root);
  const char *separator = root_length > 0 && root[root_length - 1] == '/' ? "" : "/";
  int length = snprintf(destination, capacity, "%s%s%s", root, separator, suffix);
  return length >= 0 && (size_t)length < capacity;
}

static char *trim_line_end(char *line) {
  size_t length = strlen(line);
  while (length > 0 && (line[length - 1] == '\n' || line[length - 1] == '\r'))
    line[--length] = '\0';
  return line;
}

static bool is_cpu_name(const char *name) {
  if (strncmp(name, "cpu", 3) != 0)
    return false;
  for (const unsigned char *p = (const unsigned char *)name + 3; *p; p++) {
    if (!isdigit(*p))
      return false;
  }
  return true;
}

static bool emit_cpu_counters(const char *proc_root) {
  char path[4096];
  if (!join_path(path, sizeof(path), proc_root, "stat"))
    return false;
  FILE *file = fopen(path, "r");
  if (file == NULL)
    return false;

  char *line = NULL;
  size_t capacity = 0;
  ssize_t length;
  while ((length = getline(&line, &capacity, file)) >= 0) {
    (void)length;
    char *save = NULL;
    char *name = strtok_r(line, " \t\r\n", &save);
    if (name == NULL || !is_cpu_name(name))
      continue;

    printf("CPU %s", name);
    for (char *value = strtok_r(NULL, " \t\r\n", &save);
         value != NULL;
         value = strtok_r(NULL, " \t\r\n", &save))
      printf(" %s", value);
    putchar('\n');
  }
  bool ok = !ferror(file);
  free(line);
  fclose(file);
  return ok;
}

static bool wanted_memory_key(const char *key) {
  static const char *const keys[] = {
    "MemTotal:", "MemAvailable:", "MemFree:", "Buffers:", "Cached:",
    "SReclaimable:", "Shmem:", "SwapTotal:", "SwapFree:"
  };
  for (size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); i++) {
    if (strcmp(key, keys[i]) == 0)
      return true;
  }
  return false;
}

static bool emit_memory(const char *proc_root) {
  char path[4096];
  if (!join_path(path, sizeof(path), proc_root, "meminfo"))
    return false;
  FILE *file = fopen(path, "r");
  if (file == NULL)
    return false;

  char *line = NULL;
  size_t capacity = 0;
  ssize_t length;
  while ((length = getline(&line, &capacity, file)) >= 0) {
    (void)length;
    char *save = NULL;
    char *key = strtok_r(line, " \t\r\n", &save);
    char *value = strtok_r(NULL, " \t\r\n", &save);
    if (key != NULL && value != NULL && wanted_memory_key(key))
      printf("MEM %s %s\n", key, value);
  }
  bool ok = !ferror(file);
  free(line);
  fclose(file);
  return ok;
}

static bool parse_unsigned_value(const char *text, uint64_t *value) {
  if (text == NULL || *text == '\0' || *text == '-')
    return false;
  errno = 0;
  char *end = NULL;
  unsigned long long parsed = strtoull(text, &end, 10);
  if (errno != 0 || end == text || *end != '\0')
    return false;
  *value = (uint64_t)parsed;
  return true;
}

static bool parse_signed_value(const char *text, int64_t *value) {
  if (text == NULL || *text == '\0')
    return false;
  errno = 0;
  char *end = NULL;
  long long parsed = strtoll(text, &end, 10);
  if (errno != 0 || end == text || *end != '\0')
    return false;
  *value = (int64_t)parsed;
  return true;
}

static bool read_process_stat(const char *path, pid_t *parent_pid,
                              uint64_t *cpu_ticks, uint64_t *start_ticks,
                              uint64_t *resident_pages, char *state,
                              char *name, size_t name_capacity) {
  FILE *file = fopen(path, "r");
  if (file == NULL)
    return false;

  char *line = NULL;
  size_t capacity = 0;
  ssize_t length = getline(&line, &capacity, file);
  fclose(file);
  if (length < 0) {
    free(line);
    return false;
  }

  char *open = strchr(line, '(');
  char *close = strrchr(line, ')');
  if (open == NULL || close == NULL || close <= open || close[1] != ' ') {
    free(line);
    return false;
  }
  size_t name_length = (size_t)(close - open - 1);
  if (name_length >= name_capacity)
    name_length = name_capacity - 1;
  memcpy(name, open + 1, name_length);
  name[name_length] = '\0';

  char *fields[22] = {0};
  size_t field_count = 0;
  char *save = NULL;
  for (char *field = strtok_r(close + 2, " \t\r\n", &save);
       field != NULL && field_count < sizeof(fields) / sizeof(fields[0]);
       field = strtok_r(NULL, " \t\r\n", &save))
    fields[field_count++] = field;

  int64_t parsed_parent = 0;
  int64_t parsed_resident = 0;
  uint64_t user_ticks = 0;
  uint64_t system_ticks = 0;
  bool valid = field_count >= 22 && fields[0][0] != '\0'
      && parse_signed_value(fields[1], &parsed_parent)
      && parse_unsigned_value(fields[11], &user_ticks)
      && parse_unsigned_value(fields[12], &system_ticks)
      && parse_unsigned_value(fields[19], start_ticks)
      && parse_signed_value(fields[21], &parsed_resident)
      && parsed_parent >= 0;
  if (!valid) {
    free(line);
    return false;
  }

  if (UINT64_MAX - user_ticks < system_ticks) {
    free(line);
    return false;
  }
  *parent_pid = (pid_t)parsed_parent;
  *cpu_ticks = user_ticks + system_ticks;
  *resident_pages = parsed_resident > 0 ? (uint64_t)parsed_resident : 0;
  *state = fields[0][0];
  free(line);
  return true;
}

static bool read_process_uid(const char *path, uid_t *uid) {
  FILE *file = fopen(path, "r");
  if (file == NULL)
    return false;

  char *line = NULL;
  size_t capacity = 0;
  ssize_t length;
  bool found = false;
  while ((length = getline(&line, &capacity, file)) >= 0) {
    (void)length;
    if (strncmp(line, "Uid:", 4) != 0)
      continue;
    char *value = line + 4;
    while (isspace((unsigned char)*value))
      value++;
    uint64_t parsed = 0;
    if (parse_unsigned_value(strtok(value, " \t\r\n"), &parsed)
        && parsed <= (uint64_t)(uid_t)-1) {
      *uid = (uid_t)parsed;
      found = true;
    }
    break;
  }
  free(line);
  fclose(file);
  return found;
}

static char *read_process_command(const char *path, const char *fallback) {
  FILE *file = fopen(path, "r");
  if (file == NULL)
    return strdup(fallback);

  size_t capacity = 4096;
  char *command = malloc(capacity);
  if (command == NULL) {
    fclose(file);
    return NULL;
  }
  size_t length = 0;
  int character;
  while (length + 1 < capacity && (character = fgetc(file)) != EOF) {
    unsigned char value = (unsigned char)character;
    command[length++] = value == '\0' ? ' ' : (char)value;
  }
  fclose(file);
  while (length > 0 && command[length - 1] == ' ')
    length--;
  command[length] = '\0';
  if (length == 0) {
    free(command);
    return strdup(fallback);
  }
  return command;
}

static void print_sanitized_field(const char *value) {
  for (const unsigned char *character = (const unsigned char *)value;
       *character != '\0';
       character++) {
    if (*character == '|' || *character == '\t' || *character == '\n'
        || *character == '\r' || *character < 0x20)
      putchar(' ');
    else
      putchar(*character);
  }
}

static bool read_total_cpu_ticks(const char *proc_root, uint64_t *total) {
  char path[4096];
  if (!join_path(path, sizeof(path), proc_root, "stat"))
    return false;
  FILE *file = fopen(path, "r");
  if (file == NULL)
    return false;

  char name[16];
  unsigned long long counter = 0;
  uint64_t sum = 0;
  bool ok = fscanf(file, "%15s", name) == 1 && strcmp(name, "cpu") == 0;
  for (size_t index = 0; ok && index < 8; index++) {
    if (fscanf(file, "%llu", &counter) != 1
        || UINT64_MAX - sum < (uint64_t)counter) {
      ok = false;
      break;
    }
    sum += (uint64_t)counter;
  }
  fclose(file);
  if (ok)
    *total = sum;
  return ok;
}

static bool read_total_memory_kb(const char *proc_root, uint64_t *total) {
  char path[4096];
  if (!join_path(path, sizeof(path), proc_root, "meminfo"))
    return false;
  FILE *file = fopen(path, "r");
  if (file == NULL)
    return false;

  char key[64];
  unsigned long long value = 0;
  bool found = false;
  while (fscanf(file, "%63s %llu", key, &value) == 2) {
    if (strcmp(key, "MemTotal:") == 0) {
      *total = (uint64_t)value;
      found = true;
      break;
    }
    int character;
    while ((character = fgetc(file)) != '\n' && character != EOF) {}
  }
  fclose(file);
  return found && *total > 0;
}

static bool emit_process_list(const char *proc_root) {
  uint64_t total_cpu_ticks = 0;
  uint64_t total_memory_kb = 0;
  if (!read_total_cpu_ticks(proc_root, &total_cpu_ticks)
      || !read_total_memory_kb(proc_root, &total_memory_kb)) {
    fprintf(stderr, "could not read CPU or memory counters from %s\n", proc_root);
    return false;
  }

  long page_size = sysconf(_SC_PAGESIZE);
  if (page_size <= 0)
    page_size = 4096;
  printf("SELF|%lu\n", (unsigned long)getuid());
  printf("CPU_TOTAL|%llu\n", (unsigned long long)total_cpu_ticks);

  DIR *directory = opendir(proc_root);
  if (directory == NULL) {
    fprintf(stderr, "could not open %s\n", proc_root);
    return false;
  }

  struct dirent *entry;
  while ((entry = readdir(directory)) != NULL) {
    char *end = NULL;
    errno = 0;
    long parsed_pid = strtol(entry->d_name, &end, 10);
    if (errno != 0 || end == entry->d_name || *end != '\0'
        || parsed_pid <= 0 || parsed_pid > INT_MAX)
      continue;

    char suffix[128];
    char stat_path[4096];
    char status_path[4096];
    char command_path[4096];
    int length = snprintf(suffix, sizeof(suffix), "%ld/stat", parsed_pid);
    if (length < 0 || (size_t)length >= sizeof(suffix)
        || !join_path(stat_path, sizeof(stat_path), proc_root, suffix))
      continue;
    length = snprintf(suffix, sizeof(suffix), "%ld/status", parsed_pid);
    if (length < 0 || (size_t)length >= sizeof(suffix)
        || !join_path(status_path, sizeof(status_path), proc_root, suffix))
      continue;
    length = snprintf(suffix, sizeof(suffix), "%ld/cmdline", parsed_pid);
    if (length < 0 || (size_t)length >= sizeof(suffix)
        || !join_path(command_path, sizeof(command_path), proc_root, suffix))
      continue;

    pid_t parent_pid = 0;
    uint64_t cpu_ticks = 0;
    uint64_t start_ticks = 0;
    uint64_t resident_pages = 0;
    char state = '?';
    char name[256];
    uid_t uid = 0;
    if (!read_process_stat(stat_path, &parent_pid, &cpu_ticks, &start_ticks,
          &resident_pages, &state, name, sizeof(name))
        || !read_process_uid(status_path, &uid))
      continue;

    if ((uint64_t)page_size > UINT64_MAX / (resident_pages ? resident_pages : 1))
      continue;
    uint64_t memory_kb = resident_pages * (uint64_t)page_size / 1024;
    double memory_percent = (double)memory_kb / (double)total_memory_kb * 100.0;
    char *command = read_process_command(command_path, name);
    if (command == NULL) {
      closedir(directory);
      return false;
    }

    printf("PROCESS|%ld|%ld|%lu|%.2f|%llu|%c|",
      parsed_pid, (long)parent_pid, (unsigned long)uid, memory_percent,
      (unsigned long long)memory_kb, state);
    print_sanitized_field(name);
    putchar('|');
    print_sanitized_field(command);
    putchar('\n');
    printf("TICKS|%ld|%llu|%llu\n", parsed_pid,
      (unsigned long long)start_ticks, (unsigned long long)cpu_ticks);
    free(command);
  }
  bool ok = !ferror(stdout);
  closedir(directory);
  return ok;
}

static bool cpu_info_key(const char *key) {
  return strcmp(key, "model name") == 0
      || strcmp(key, "Hardware") == 0
      || strcmp(key, "Processor") == 0;
}

static bool emit_cpu_model_and_cores(const char *proc_root) {
  char path[4096];
  if (!join_path(path, sizeof(path), proc_root, "cpuinfo"))
    return false;
  FILE *file = fopen(path, "r");
  if (file == NULL)
    return false;

  bool model_emitted = false;
  size_t cores = 0;
  char *line = NULL;
  size_t capacity = 0;
  ssize_t length;
  while ((length = getline(&line, &capacity, file)) >= 0) {
    (void)length;
    trim_line_end(line);
    if (strncmp(line, "processor", 9) == 0
        && (line[9] == ':' || isspace((unsigned char)line[9])))
      cores++;

    char *colon = strchr(line, ':');
    if (colon == NULL || model_emitted)
      continue;
    *colon = '\0';
    char *key = line;
    while (isspace((unsigned char)*key))
      key++;
    char *key_end = key + strlen(key);
    while (key_end > key && isspace((unsigned char)key_end[-1]))
      *--key_end = '\0';
    if (!cpu_info_key(key))
      continue;

    char *model = colon + 1;
    while (*model == ' ' || *model == '\t')
      model++;
    printf("MODEL %s\n", model);
    model_emitted = true;
  }
  bool ok = !ferror(file);
  free(line);
  fclose(file);
  if (!ok)
    return false;
  printf("CORES %zu\n", cores);
  return true;
}

static bool append_string(StringList *list, const char *value) {
  if (list->length == list->capacity) {
    size_t capacity = list->capacity == 0 ? 8 : list->capacity * 2;
    if (capacity < list->capacity || capacity > SIZE_MAX / sizeof(*list->items))
      return false;
    char **items = realloc(list->items, capacity * sizeof(*items));
    if (items == NULL)
      return false;
    list->items = items;
    list->capacity = capacity;
  }
  list->items[list->length] = strdup(value);
  if (list->items[list->length] == NULL)
    return false;
  list->length++;
  return true;
}

static int compare_strings(const void *left, const void *right) {
  const char *const *a = left;
  const char *const *b = right;
  return strcmp(*a, *b);
}

static void free_strings(StringList *list) {
  for (size_t i = 0; i < list->length; i++)
    free(list->items[i]);
  free(list->items);
}

static bool read_value(const char *path, char *value, size_t capacity) {
  FILE *file = fopen(path, "r");
  if (file == NULL)
    return false;
  bool ok = fgets(value, (int)capacity, file) != NULL;
  fclose(file);
  if (ok)
    trim_line_end(value);
  return ok;
}

static bool parse_temperature(const char *text, long *temperature) {
  if (*text == '\0')
    return false;
  for (const unsigned char *p = (const unsigned char *)text; *p; p++) {
    if (!isdigit(*p))
      return false;
  }
  errno = 0;
  char *end = NULL;
  long value = strtol(text, &end, 10);
  if (errno != 0 || end == text || *end != '\0' || value < 20000 || value > 120000)
    return false;
  *temperature = value / 1000;
  return true;
}

static long find_temperature(const char *sys_root) {
  char thermal_path[4096];
  if (!join_path(thermal_path, sizeof(thermal_path), sys_root, "class/thermal"))
    return 0;
  DIR *directory = opendir(thermal_path);
  if (directory == NULL)
    return 0;

  StringList zones = {0};
  struct dirent *entry;
  bool allocation_failed = false;
  while ((entry = readdir(directory)) != NULL) {
    if (strncmp(entry->d_name, "thermal_zone", 12) == 0
        && !append_string(&zones, entry->d_name)) {
      allocation_failed = true;
      break;
    }
  }
  closedir(directory);
  if (allocation_failed) {
    free_strings(&zones);
    return 0;
  }
  if (zones.length > 1)
    qsort(zones.items, zones.length, sizeof(*zones.items), compare_strings);

  static const char *const preferred_types[] = {
    "x86_pkg_temp", "TCPU_PCI", "TCPU"
  };
  long result = 0;
  for (size_t type = 0; type < sizeof(preferred_types) / sizeof(preferred_types[0]); type++) {
    for (size_t zone = 0; zone < zones.length; zone++) {
      char suffix[4096];
      char path[4096];
      int length = snprintf(suffix, sizeof(suffix), "class/thermal/%s/type", zones.items[zone]);
      if (length < 0 || (size_t)length >= sizeof(suffix)
          || !join_path(path, sizeof(path), sys_root, suffix))
        continue;
      char value[256];
      if (!read_value(path, value, sizeof(value))
          || strcmp(value, preferred_types[type]) != 0)
        continue;

      length = snprintf(suffix, sizeof(suffix), "class/thermal/%s/temp", zones.items[zone]);
      if (length < 0 || (size_t)length >= sizeof(suffix)
          || !join_path(path, sizeof(path), sys_root, suffix)
          || !read_value(path, value, sizeof(value))
          || !parse_temperature(value, &result))
        continue;
      goto done;
    }
  }

done:
  free_strings(&zones);
  return result;
}

static bool parse_arguments(int argc, char **argv, const char **proc_root,
                            const char **sys_root, bool *processes_only) {
  *proc_root = "/proc";
  *sys_root = "/sys";
  *processes_only = false;
  for (int i = 1; i < argc; i++) {
    if (strcmp(argv[i], "--processes") == 0) {
      *processes_only = true;
    } else if (strcmp(argv[i], "--proc-root") == 0 && i + 1 < argc) {
      *proc_root = argv[++i];
    } else if (strcmp(argv[i], "--sys-root") == 0 && i + 1 < argc) {
      *sys_root = argv[++i];
    } else {
      fprintf(stderr, "usage: %s [--processes] [--proc-root PATH] [--sys-root PATH]\n",
        argv[0]);
      return false;
    }
  }
  return true;
}

int main(int argc, char **argv) {
  const char *proc_root;
  const char *sys_root;
  bool processes_only;
  if (!parse_arguments(argc, argv, &proc_root, &sys_root, &processes_only))
    return 2;
  if (processes_only)
    return emit_process_list(proc_root) ? 0 : 1;
  if (!emit_cpu_counters(proc_root)
      || !emit_memory(proc_root)
      || !emit_cpu_model_and_cores(proc_root))
    return 1;
  printf("TEMP %ld\n", find_temperature(sys_root));
  return 0;
}

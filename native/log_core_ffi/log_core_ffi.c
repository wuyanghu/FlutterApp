#include "log_core_ffi.h"

#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// 一条日志。tag / msg 都是核心自己 malloc 的副本，
// 调用方的字符串用完即可释放，内存所有权不跨边界共享。
typedef struct {
  int32_t level;
  char *tag;
  char *msg;
} LCEntry;

static LCEntry *g_entries = NULL;
static int32_t g_capacity = 0;
static int32_t g_head = 0;   // 下一个要写入的槽位
static int32_t g_count = 0;  // 当前条数，<= g_capacity
static int64_t g_dropped = 0;
static int32_t g_min_level = LC_LEVEL_DEBUG;
static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;

static char *lc_strdup(const char *src) {
  size_t len = strlen(src);
  char *dst = (char *)malloc(len + 1);
  if (dst != NULL) {
    memcpy(dst, src, len + 1);
  }
  return dst;
}

static const char *level_name(int32_t level) {
  switch (level) {
    case LC_LEVEL_DEBUG:
      return "D";
    case LC_LEVEL_INFO:
      return "I";
    case LC_LEVEL_WARN:
      return "W";
    case LC_LEVEL_ERROR:
      return "E";
    default:
      return "?";
  }
}

static void free_entry(LCEntry *entry) {
  if (entry == NULL) {
    return;
  }
  free(entry->tag);
  free(entry->msg);
  entry->tag = NULL;
  entry->msg = NULL;
}

static void free_all_locked(void) {
  if (g_entries == NULL) {
    return;
  }
  for (int32_t i = 0; i < g_capacity; i++) {
    free_entry(&g_entries[i]);
  }
  free(g_entries);
  g_entries = NULL;
}

int32_t lc_init(int32_t capacity) {
  if (capacity <= 0) {
    capacity = 256;
  }

  pthread_mutex_lock(&g_lock);
  free_all_locked();
  g_entries = (LCEntry *)calloc((size_t)capacity, sizeof(LCEntry));
  g_capacity = (g_entries != NULL) ? capacity : 0;
  g_head = 0;
  g_count = 0;
  g_dropped = 0;
  g_min_level = LC_LEVEL_DEBUG;
  pthread_mutex_unlock(&g_lock);

  return g_capacity;
}

int32_t lc_write(int32_t level, const char *tag, const char *msg) {
  if (tag == NULL || msg == NULL) {
    return -1;
  }
  if (level < LC_LEVEL_DEBUG) {
    level = LC_LEVEL_DEBUG;
  } else if (level > LC_LEVEL_ERROR) {
    level = LC_LEVEL_ERROR;
  }

  pthread_mutex_lock(&g_lock);
  if (g_entries == NULL || g_capacity == 0) {
    pthread_mutex_unlock(&g_lock);
    return -2;
  }
  if (level < g_min_level) {
    pthread_mutex_unlock(&g_lock);
    return 1;
  }

  LCEntry *slot = &g_entries[g_head];
  if (g_count == g_capacity) {
    // 满了就覆盖最旧的那条，丢弃计数 +1。
    free_entry(slot);
    g_dropped++;
  }

  slot->level = level;
  slot->tag = lc_strdup(tag);
  slot->msg = lc_strdup(msg);
  if (slot->tag == NULL || slot->msg == NULL) {
    free_entry(slot);
    pthread_mutex_unlock(&g_lock);
    return -3;
  }

  g_head = (g_head + 1) % g_capacity;
  if (g_count < g_capacity) {
    g_count++;
  }
  pthread_mutex_unlock(&g_lock);

  return 0;
}

void lc_set_min_level(int32_t level) {
  if (level < LC_LEVEL_DEBUG) {
    level = LC_LEVEL_DEBUG;
  } else if (level > LC_LEVEL_ERROR) {
    level = LC_LEVEL_ERROR;
  }
  pthread_mutex_lock(&g_lock);
  g_min_level = level;
  pthread_mutex_unlock(&g_lock);
}

int32_t lc_count(void) {
  pthread_mutex_lock(&g_lock);
  int32_t count = g_count;
  pthread_mutex_unlock(&g_lock);
  return count;
}

int64_t lc_dropped(void) {
  pthread_mutex_lock(&g_lock);
  int64_t dropped = g_dropped;
  pthread_mutex_unlock(&g_lock);
  return dropped;
}

int32_t lc_drain(char *out, int32_t cap) {
  pthread_mutex_lock(&g_lock);

  if (g_entries == NULL || g_count == 0) {
    pthread_mutex_unlock(&g_lock);
    if (out != NULL && cap > 0) {
      out[0] = '\0';
    }
    return 0;
  }

  // 先算需要多少字节（不含结尾 '\0'），一条一行：LEVEL|tag|msg\n
  int64_t needed = 0;
  int32_t oldest = ((g_head - g_count) % g_capacity + g_capacity) % g_capacity;
  for (int32_t i = 0; i < g_count; i++) {
    const LCEntry *entry = &g_entries[(oldest + i) % g_capacity];
    needed += (int64_t)strlen(level_name(entry->level)) + 1;
    needed += (int64_t)strlen(entry->tag) + 1;
    needed += (int64_t)strlen(entry->msg) + 1;
  }

  // 容量不够：不写入，返回负的需求量，调用方扩容后重试。
  if (out == NULL || (int64_t)cap < needed + 1) {
    pthread_mutex_unlock(&g_lock);
    return (int32_t)(-needed);
  }

  int32_t pos = 0;
  for (int32_t i = 0; i < g_count; i++) {
    LCEntry *entry = &g_entries[(oldest + i) % g_capacity];
    int written = snprintf(out + pos, (size_t)(cap - pos), "%s|%s|%s\n",
                           level_name(entry->level), entry->tag, entry->msg);
    if (written > 0) {
      pos += written;
    }
    free_entry(entry);
  }
  out[pos] = '\0';

  g_head = 0;
  g_count = 0;
  pthread_mutex_unlock(&g_lock);

  return pos;
}

void lc_clear(void) {
  pthread_mutex_lock(&g_lock);
  if (g_entries != NULL) {
    for (int32_t i = 0; i < g_capacity; i++) {
      free_entry(&g_entries[i]);
    }
  }
  g_head = 0;
  g_count = 0;
  pthread_mutex_unlock(&g_lock);
}

const char *lc_version(void) {
  return "log-core 1.0.0";
}

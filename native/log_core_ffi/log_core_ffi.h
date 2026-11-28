#ifndef LOG_CORE_FFI_H
#define LOG_CORE_FFI_H

#include <stdint.h>

// 跨语言导出符号：默认可见 + used，防止 iOS 链接时被 -dead_strip 去掉。
#if defined(_WIN32)
#define LC_EXPORT __declspec(dllexport)
#elif defined(__GNUC__) || defined(__clang__)
#define LC_EXPORT __attribute__((visibility("default"))) __attribute__((used))
#else
#define LC_EXPORT
#endif

// 日志级别，数值越大越严重。
enum {
  LC_LEVEL_DEBUG = 0,
  LC_LEVEL_INFO = 1,
  LC_LEVEL_WARN = 2,
  LC_LEVEL_ERROR = 3,
};

// 初始化环形缓冲，capacity 是最多保留的条数（<= 0 时用默认 256）。
// 重复调用会清空并重建。返回实际容量。
LC_EXPORT int32_t lc_init(int32_t capacity);

// 写一条日志。
// 返回 0 成功；1 表示被级别过滤（不算丢弃）；负数表示失败（未初始化 / 参数为空）。
// tag 与 msg 是 UTF-8 C 字符串，核心内部会拷贝一份，调用方用完即可释放。
LC_EXPORT int32_t lc_write(int32_t level, const char *tag, const char *msg);

// 设置最低级别，低于该级别的写入直接过滤，默认 LC_LEVEL_DEBUG。
LC_EXPORT void lc_set_min_level(int32_t level);

// 当前缓冲里的条数。
LC_EXPORT int32_t lc_count(void);

// 因容量不足被环形覆盖掉的条数。
LC_EXPORT int64_t lc_dropped(void);

// 把缓冲内容序列化成 "LEVEL|tag|msg\n" 写入 out，写完清空缓冲。
// cap 是 out 的字节容量（含结尾 '\0'）。
// 返回写入的字节数（不含 '\0'）；cap 不够时不写入，返回负的需求量，供调用方扩容后重试。
// 用法：先用 (NULL, 0) 问长度，再分配 needed+1 调一次。
LC_EXPORT int32_t lc_drain(char *out, int32_t cap);

// 清空缓冲，不产生输出。
LC_EXPORT void lc_clear(void);

// 版本号常量字符串，只读，调用方不要 free。
LC_EXPORT const char *lc_version(void);

#endif  // LOG_CORE_FFI_H

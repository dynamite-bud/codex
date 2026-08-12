#include <stddef.h>

_Bool codex_atomic_is_lock_free(size_t size, const volatile void *ptr)
    __asm__("__atomic_is_lock_free");

_Bool codex_atomic_is_lock_free(size_t size, const volatile void *ptr)
{
    (void)size;
    (void)ptr;
    return 0;
}

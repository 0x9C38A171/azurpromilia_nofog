/* Android launcher + minimal Mojo-runtime shims.
   Provides main(), joins argv with '\n', and supplies the three
   KGEN_CompilerRT_* symbols that high-level Mojo (List/String) needs. */
#include <stdio.h>
#include <stdlib.h>
#include <stdarg.h>
#include <stdint.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>

/* Recursively collect regular files whose name ends in ".r" under root,
   writing newline-separated paths into out[cap]. Returns bytes written or -1. */
static int nofog_rec_add(char *out, long cap, size_t *len, const char *s) {
    size_t L = strlen(s);
    if (*len + L + 1 > (size_t)cap) return -1;
    memcpy(out + *len, s, L);
    *len += L;
    out[(*len)++] = '\n';
    return 0;
}
static int nofog_walk_r(const char *dir, char *out, long cap, size_t *len) {
    DIR *d = opendir(dir);
    if (!d) return 0;
    int err = 0;
    struct dirent *e;
    while ((e = readdir(d)) != NULL) {
        if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, "..")) continue;
        char path[4096];
        int k = snprintf(path, sizeof(path), "%s/%s", dir, e->d_name);
        if (k <= 0 || k >= (int)sizeof(path)) continue;
        struct stat st;
        if (lstat(path, &st) != 0) continue;
        if (S_ISDIR(st.st_mode)) {
            if (nofog_walk_r(path, out, cap, len) != 0) { err = -1; break; }
        } else {
            size_t L = strlen(path);
            if (L > 2 && path[L-2] == '.' && path[L-1] == 'r') {
                if (nofog_rec_add(out, cap, len, path) != 0) { err = -1; break; }
            }
        }
    }
    closedir(d);
    return err;
}
long nofog_find_r(const char *root, char *out, long cap) {
    size_t len = 0;
    if (nofog_walk_r(root, out, cap, &len) != 0) return -1;
    return (long)len;
}

void *KGEN_CompilerRT_AlignedAlloc(int64_t alignment, int64_t size) {
    if (alignment < (int64_t)sizeof(void *)) alignment = (int64_t)sizeof(void *);
    void *p = NULL;
    if (posix_memalign(&p, (size_t)alignment, (size_t)(size > 0 ? size : 1)) != 0)
        return NULL;
    return p;
}
void KGEN_CompilerRT_AlignedFree(void *p) { free(p); }
int KGEN_CompilerRT_fprintf(int64_t stream, const char *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    int r = vfprintf((FILE *)stream, fmt, ap);
    va_end(ap); return r;
}

extern int nofog_main(const unsigned char *p, long n);

int main(int argc, char **argv) {
    size_t tot = 1;
    for (int i = 0; i < argc; i++) tot += strlen(argv[i]) + 1;
    char *buf = (char *)malloc(tot);
    if (!buf) return 127;
    size_t o = 0;
    for (int i = 0; i < argc; i++) {
        size_t L = strlen(argv[i]);
        memcpy(buf + o, argv[i], L); o += L; buf[o++] = '\n';
    }
    buf[o] = 0;
    int r = nofog_main((const unsigned char *)buf, (long)o);
    free(buf);
    return r;
}

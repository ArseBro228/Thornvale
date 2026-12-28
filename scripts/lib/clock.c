// Makes a Postgres server repeatable: a library loaded into it (LD_PRELOAD) that answers for the system's clock and dice.
// The file named by CLOCK_FILE has a row of 16 bytes for every process id: { double now; uint64 seed; }
//   now > 0   this process sees exactly this moment (seconds since 1970) until the row says something else: its clock stands still
//   seed      gen_random_uuid(), and with it the game's rnd(), gives the same row of values after every change of the seed
//   row 0     seconds that are added to the real clock of every process without a moment of its own
// Built by clock.mjs, without a libc of its own: the server of the image runs on another one than its shell scripts.
#include <fcntl.h>
#include <stddef.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

#define PIDS 65536
typedef struct { double now; unsigned long long seed; } row;
static volatile row *rows;
static unsigned long long state, seen;

__attribute__((constructor)) static void start(int argc, char **argv, char **env) {
  const char *want = "CLOCK_FILE=";
  (void)argc; (void)argv;
  for (; env && *env; env++) {
    int i = 0;
    while (want[i] && (*env)[i] == want[i]) i++;
    if (want[i]) continue;
    int fd = open(*env + i, O_RDONLY);
    if (fd < 0) return;
    void *p = mmap(NULL, PIDS * sizeof(row), PROT_READ, MAP_SHARED, fd, 0);
    close(fd);
    if (p != MAP_FAILED) rows = p;
    return;
  }
}

static volatile row *mine(void) {
  long p = rows ? getpid() : 0;
  return p > 0 && p < PIDS && rows[p].now > 0 ? &rows[p] : NULL;
}

int clock_gettime(clockid_t c, struct timespec *t) {
  int wall = c == CLOCK_REALTIME || c == CLOCK_REALTIME_COARSE;
  volatile row *r = wall ? mine() : NULL;
  if (r) {
    double now = r->now;
    t->tv_sec = (long)now;
    t->tv_nsec = (long)((now - (double)(long)now) * 1e6) * 1000; // whole microseconds, as Postgres counts
    return 0;
  }
  if (syscall(SYS_clock_gettime, c, t)) return -1;
  if (wall && rows) t->tv_sec += (long)rows[0].now;
  return 0;
}

int gettimeofday(struct timeval *restrict v, void *restrict zone) {
  struct timespec t;
  (void)zone;
  clock_gettime(CLOCK_REALTIME, &t);
  v->tv_sec = t.tv_sec;
  v->tv_usec = t.tv_nsec / 1000;
  return 0;
}

time_t time(time_t *p) {
  struct timespec t;
  clock_gettime(CLOCK_REALTIME, &t);
  if (p) *p = t.tv_sec;
  return t.tv_sec;
}

// What Postgres takes its strong random bytes from (OpenSSL's name). splitmix64 for a process with a moment of its own.
int RAND_bytes(unsigned char *b, int n) {
  volatile row *r = mine();
  if (!r) {
    while (n > 0) {
      long got = syscall(SYS_getrandom, b, n, 0);
      if (got <= 0) return 0;
      b += got;
      n -= (int)got;
    }
    return 1;
  }
  if (r->seed != seen) state = seen = r->seed;
  for (int i = 0; i < n;) {
    unsigned long long z = (state += 0x9e3779b97f4a7c15ULL);
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
    z ^= z >> 31;
    for (int j = 0; j < 8 && i < n; j++, i++) b[i] = (unsigned char)(z >> (8 * j));
  }
  return 1;
}

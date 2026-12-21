/*
 * press.c — a C stand-in for the two-hand control of a small hydraulic press.
 *
 * There is no hardware in this sample. This program plays the press
 * controller. "left down|up" and "right down|up" are the two buttons. The
 * press runs only while both are held and the second went down within 500 ms
 * of the first, by the controller's own clock. Letting go of either stops it;
 * running again needs both released first. Each decision is reported as an
 * event, and the state every 0.3 s.
 *
 *   in:  left down | right down | left up | right up
 *   out: {"event":"refused: right came 3.1 s after left · release both, press together"}
 *        {"press":"running","left":1,"right":1}
 *
 * Build: cc -O2 -o press press.c
 */
#include <stdio.h>
#include <string.h>
#include <sys/select.h>
#include <sys/time.h>

#define WINDOW_MS 500

static long long now_ms(void) {
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return (long long)tv.tv_sec * 1000 + tv.tv_usec / 1000;
}

int main(void) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    /* Unbuffered: a second command already sent must stay visible to select(). */
    setvbuf(stdin, NULL, _IONBF, 0);
    int held[2] = { 0, 0 }, running = 0, armed = 1;   /* armed: both were released since the last cycle */
    long long down_at[2] = { 0, 0 }, last = 0;
    const char *names[2] = { "left", "right" };
    char line[32];
    for (;;) {
        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(0, &fds);
        struct timeval tv = { 0, 100000 };
        if (select(1, &fds, NULL, NULL, &tv) > 0) {
            if (!fgets(line, sizeof line, stdin)) return 0;
            char side[8], dir[8];
            if (sscanf(line, "%7s %7s", side, dir) == 2) {
                int i = strcmp(side, "left") == 0 ? 0 : strcmp(side, "right") == 0 ? 1 : -1;
                if (i >= 0 && strcmp(dir, "down") == 0 && !held[i]) {
                    held[i] = 1;
                    down_at[i] = now_ms();
                    int j = 1 - i;
                    if (held[j]) {
                        long long gap = down_at[i] - down_at[j];
                        if (!armed) {
                            printf("{\"event\":\"refused: release both buttons before the next stroke\"}\n");
                        } else if (gap > WINDOW_MS) {
                            printf("{\"event\":\"refused: %s came %.1f s after %s · release both, press together\"}\n",
                                   names[i], gap / 1000.0, names[j]);
                            armed = 0;
                        } else {
                            running = 1;
                            armed = 0;
                            printf("{\"event\":\"running · both pressed within %lld ms\"}\n", gap);
                        }
                    }
                } else if (i >= 0 && strcmp(dir, "up") == 0 && held[i]) {
                    held[i] = 0;
                    if (running) {
                        running = 0;
                        printf("{\"event\":\"stopped · %s released\"}\n", names[i]);
                    }
                    if (!held[0] && !held[1]) armed = 1;
                }
            }
        }
        long long t = now_ms();
        if (t - last >= 300) {
            last = t;
            printf("{\"press\":\"%s\",\"left\":%d,\"right\":%d}\n", running ? "running" : "stopped", held[0], held[1]);
        }
    }
}

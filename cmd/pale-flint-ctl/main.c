/* SPDX-License-Identifier: GPL-3.0-or-later */
/* pale-flint-ctl — low-latency POSIX C Unix-socket IPC client for pale-flint */

#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <fcntl.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/un.h>
#include <unistd.h>

#define MAX_PAYLOAD 65536
#define INITIAL_RESP_CAP 8192
#define MAX_RESP_CAP (4 * 1024 * 1024)
#define MAX_ARGS 64

static void usage(FILE *out) {
    fputs(
        "pale-flint-ctl — IPC control CLI for pale-flint (GPL-3.0-or-later)\n"
        "\n"
        "Usage:\n"
        "  pale-flint-ctl panel toggle <name>\n"
        "  pale-flint-ctl panel open <name> [tab]\n"
        "  pale-flint-ctl panel close <name>\n"
        "  pale-flint-ctl settings <open [page]|close|toggle [page]>\n"
        "  pale-flint-ctl sysmon <open [tab]|toggle [tab]|close>\n"
        "  pale-flint-ctl files <open [path]|toggle [path]|close>\n"
        "  pale-flint-ctl launcher open [apps|emoji|svc|calc]\n"
        "  pale-flint-ctl dock <peek|show|hide|toggle>\n"
        "  pale-flint-ctl bar <peek|hide|toggle>\n"
        "  pale-flint-ctl home show\n"
        "  pale-flint-ctl session <lock|logout|menu>\n"
        "  pale-flint-ctl monitors <on|off|toggle>\n"
        "  pale-flint-ctl audio <up|down|mute|mic-mute>\n"
        "  pale-flint-ctl brightness <up|down>\n"
        "  pale-flint-ctl media <toggle|next|prev>\n"
        "  pale-flint-ctl recorder toggle\n"
        "  pale-flint-ctl screenshot <region|annotate|fullscreen|preview-dismiss>\n"
        "  pale-flint-ctl switcher <hold|next|prev|confirm|mru-next|mru-prev>\n"
        "  pale-flint-ctl osk <toggle|show|hide|split>\n"
        "  pale-flint-ctl profile set <tablet|desktop|laptop|auto>\n"
        "  pale-flint-ctl theme <toggle|dark|light>\n"
        "  pale-flint-ctl window <float|maximize|split|split-ratio|split-swap|snap-corner|stash|unstash|preview>\n"
        "  pale-flint-ctl slideover <toggle|show|hide|attach|detach|next|prev|edge|edge-swipe>\n"
        "  pale-flint-ctl gesture <swipe-h <next|prev>|home-3f>\n"
        "  pale-flint-ctl note <toggle|open|close|append <text>>\n"
        "  pale-flint-ctl display hz <rate|cycle>\n"
        "  pale-flint-ctl display extra-dim <on|off|toggle|set <0.10-0.75>>\n"
        "  pale-flint-ctl power charge-limit <on|off|toggle|set <pct>>\n"
        "  pale-flint-ctl lock peek [seconds]\n"
        "  pale-flint-ctl sleep user-wake\n"
        "  pale-flint-ctl tablet mode <fullscreen|windowed|toggle>\n"
        "  pale-flint-ctl tablet game-mode <on|off|toggle>\n"
        "  pale-flint-ctl workspace <focus <id>|next|prev>\n"
        "  pale-flint-ctl debug <state|layout>      (requires PALE_FLINT_TEST_IPC=1)\n"
        "\n"
        "Environment:\n"
        "  PALE_FLINT_SOCK         Override shell Unix socket path (default $XDG_RUNTIME_DIR/pale-flint.sock)\n"
        "  PALE_FLINT_SYSMON_SOCK  Override sysmon Unix socket path\n"
        "  PALE_FLINT_FILES_SOCK   Override files Unix socket path\n"
        "  PALE_FLINT_SETTINGS_SOCK Override settings Unix socket path\n"
        "  PALE_FLINT_QS_CONFIG    Legacy Quickshell config fallback (-c)\n"
        "  PALE_FLINT_QS_PATH      Legacy Quickshell path fallback (-p)\n",
        out);
}

static bool buf_append(char *buf, size_t cap, size_t *len, const char *s, size_t n) {
    if (*len + n >= cap) {
        return false;
    }
    memcpy(buf + *len, s, n);
    *len += n;
    buf[*len] = '\0';
    return true;
}

static bool buf_append_str(char *buf, size_t cap, size_t *len, const char *s) {
    return buf_append(buf, cap, len, s, strlen(s));
}

static bool buf_append_json_string(char *buf, size_t cap, size_t *len, const char *s) {
    if (!buf_append(buf, cap, len, "\"", 1)) return false;
    for (const unsigned char *p = (const unsigned char *)s; *p != '\0'; p++) {
        unsigned char c = *p;
        switch (c) {
        case '"':
            if (!buf_append(buf, cap, len, "\\\"", 2)) return false;
            break;
        case '\\':
            if (!buf_append(buf, cap, len, "\\\\", 2)) return false;
            break;
        case '\b':
            if (!buf_append(buf, cap, len, "\\b", 2)) return false;
            break;
        case '\f':
            if (!buf_append(buf, cap, len, "\\f", 2)) return false;
            break;
        case '\n':
            if (!buf_append(buf, cap, len, "\\n", 2)) return false;
            break;
        case '\r':
            if (!buf_append(buf, cap, len, "\\r", 2)) return false;
            break;
        case '\t':
            if (!buf_append(buf, cap, len, "\\t", 2)) return false;
            break;
        default:
            if (c < 0x20) {
                char esc[7];
                int n = snprintf(esc, sizeof(esc), "\\u%04x", (unsigned int)c);
                if (n <= 0 || !buf_append(buf, cap, len, esc, (size_t)n)) return false;
            } else {
                char ch = (char)c;
                if (!buf_append(buf, cap, len, &ch, 1)) return false;
            }
            break;
        }
    }
    return buf_append(buf, cap, len, "\"", 1);
}

static bool build_request_json(char *buf, size_t cap, size_t *out_len,
                               const char *target, const char *action,
                               const char *const *args, int argc) {
    size_t len = 0;
    buf[0] = '\0';
    if (!buf_append_str(buf, cap, &len, "{\"target\":")) return false;
    if (!buf_append_json_string(buf, cap, &len, target)) return false;
    if (!buf_append_str(buf, cap, &len, ",\"action\":")) return false;
    if (!buf_append_json_string(buf, cap, &len, action)) return false;
    if (!buf_append_str(buf, cap, &len, ",\"args\":[")) return false;
    for (int i = 0; i < argc; i++) {
        if (i > 0 && !buf_append(buf, cap, &len, ",", 1)) return false;
        if (!buf_append_json_string(buf, cap, &len, args[i] ? args[i] : "")) return false;
    }
    if (!buf_append_str(buf, cap, &len, "]}\n")) return false;
    *out_len = len;
    return true;
}

static bool resolve_socket_path(char *out, size_t cap, const char *env_override, const char *default_name) {
    const char *ov = getenv(env_override);
    if (ov && ov[0] != '\0') {
        if (strlen(ov) >= cap) return false;
        strcpy(out, ov);
        return true;
    }
    const char *xdg = getenv("XDG_RUNTIME_DIR");
    if (!xdg || xdg[0] == '\0') return false;
    int n = snprintf(out, cap, "%s/%s", xdg, default_name);
    return n > 0 && (size_t)n < cap;
}

static bool response_is_ok(const char *resp) {
    const char *p = strstr(resp, "\"ok\"");
    if (!p) return false;
    p += 4;
    while (*p == ' ' || *p == '\t') p++;
    if (*p != ':') return false;
    p++;
    while (*p == ' ' || *p == '\t') p++;
    return strncmp(p, "true", 4) == 0;
}

/* Returns:
 *  0  -> dispatched and server replied ok:true
 *  1  -> connected and server replied ok:false (or protocol error)
 * -1  -> socket unavailable (ENOENT / ECONNREFUSED / etc.); caller may fallback
 */
static int send_unix_command(const char *sock_path, const char *payload, size_t payload_len,
                             bool print_stdout) {
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = AF_UNIX;
    if (strlen(sock_path) >= sizeof(addr.sun_path)) {
        return -1;
    }
    strcpy(addr.sun_path, sock_path);

    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) {
        return -1;
    }

    struct timeval tv;
    tv.tv_sec = print_stdout ? 5 : 2;
    tv.tv_usec = 0;
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        close(fd);
        return -1;
    }

    size_t sent = 0;
    while (sent < payload_len) {
        ssize_t w = write(fd, payload + sent, payload_len - sent);
        if (w < 0) {
            if (errno == EINTR) continue;
            close(fd);
            fprintf(stderr, "pale-flint-ctl: socket write failed: %s\n", strerror(errno));
            return 1;
        }
        sent += (size_t)w;
    }

    size_t cap = INITIAL_RESP_CAP;
    char *resp = (char *)malloc(cap);
    if (!resp) {
        close(fd);
        fprintf(stderr, "pale-flint-ctl: out of memory\n");
        return 1;
    }
    size_t rlen = 0;
    resp[0] = '\0';
    for (;;) {
        if (rlen + 1 >= cap) {
            if (cap >= MAX_RESP_CAP) {
                break;
            }
            size_t next_cap = cap * 2;
            if (next_cap > MAX_RESP_CAP) next_cap = MAX_RESP_CAP;
            char *grown = (char *)realloc(resp, next_cap);
            if (!grown) {
                free(resp);
                close(fd);
                fprintf(stderr, "pale-flint-ctl: out of memory\n");
                return 1;
            }
            resp = grown;
            cap = next_cap;
        }
        ssize_t r = read(fd, resp + rlen, cap - 1 - rlen);
        if (r < 0) {
            if (errno == EINTR) continue;
            free(resp);
            close(fd);
            fprintf(stderr, "pale-flint-ctl: socket read failed: %s\n", strerror(errno));
            return 1;
        }
        if (r == 0) break;
        char *nl = (char *)memchr(resp + rlen, '\n', (size_t)r);
        rlen += (size_t)r;
        resp[rlen] = '\0';
        if (nl != NULL) break;
    }
    resp[rlen] = '\0';
    close(fd);

    while (rlen > 0 && (resp[rlen - 1] == '\n' || resp[rlen - 1] == '\r')) {
        resp[--rlen] = '\0';
    }

    if (response_is_ok(resp)) {
        if (print_stdout && rlen > 0) {
            fwrite(resp, 1, rlen, stdout);
            fputc('\n', stdout);
        }
        free(resp);
        return 0;
    }

    if (rlen > 0) {
        fprintf(stderr, "pale-flint-ctl: %s\n", resp);
    } else {
        fprintf(stderr, "pale-flint-ctl: empty response from server\n");
    }
    free(resp);
    return 1;
}

static int exec_qs_fallback(const char *target, const char *action,
                            const char *const *args, int argc) {
    char *argv[MAX_ARGS + 12];
    int n = 0;
#ifdef PALE_FLINT_DEFAULT_QS_BIN
    const char *qs_bin = PALE_FLINT_DEFAULT_QS_BIN;
#else
    const char *qs_bin = "qs";
#endif
    argv[n++] = (char *)qs_bin;

    const char *qs_cfg = getenv("PALE_FLINT_QS_CONFIG");
    const char *qs_path = getenv("PALE_FLINT_QS_PATH");
#ifdef PALE_FLINT_DEFAULT_QS_PATH
    if (!qs_path || qs_path[0] == '\0') {
        qs_path = PALE_FLINT_DEFAULT_QS_PATH;
    }
#endif
    if (qs_cfg && qs_cfg[0] != '\0') {
        argv[n++] = "-c";
        argv[n++] = (char *)qs_cfg;
    } else if (qs_path && qs_path[0] != '\0') {
        argv[n++] = "-p";
        argv[n++] = (char *)qs_path;
    } else {
        argv[n++] = "-c";
        argv[n++] = "pale-flint";
    }

    argv[n++] = "ipc";
    argv[n++] = "call";
    argv[n++] = "--";
    argv[n++] = (char *)target;
    argv[n++] = (char *)action;
    for (int i = 0; i < argc && n < MAX_ARGS + 11; i++) {
        argv[n++] = (char *)args[i];
    }
    argv[n] = NULL;

    execvp(qs_bin, argv);
    if (strcmp(qs_bin, "qs") != 0) {
        argv[0] = "qs";
        execvp("qs", argv);
    }
    fprintf(stderr, "pale-flint-ctl: failed to connect to shell socket and qs fallback failed: %s\n",
            strerror(errno));
    return 1;
}

static int spawn_detached_app(const char *bin_env, const char *default_bin,
                              const char *init_env_key, const char *init_env_val) {
    pid_t pid = fork();
    if (pid < 0) {
        fprintf(stderr, "pale-flint-ctl: fork failed: %s\n", strerror(errno));
        return 1;
    }
    if (pid > 0) {
        return 0;
    }

    setsid();
    int devnull = open("/dev/null", O_RDWR);
    if (devnull >= 0) {
        dup2(devnull, STDIN_FILENO);
        dup2(devnull, STDOUT_FILENO);
        dup2(devnull, STDERR_FILENO);
        if (devnull > STDERR_FILENO) close(devnull);
    }

    if (init_env_key && init_env_val) {
        setenv(init_env_key, init_env_val, 1);
    }

    const char *override = bin_env ? getenv(bin_env) : NULL;
    if (override && override[0] != '\0') {
        execlp(override, override, (char *)NULL);
        _exit(127);
    }

    execlp(default_bin, default_bin, (char *)NULL);

    char self_path[4096];
    ssize_t slen = readlink("/proc/self/exe", self_path, sizeof(self_path) - 1);
    if (slen > 0) {
        self_path[slen] = '\0';
        char *slash = strrchr(self_path, '/');
        if (slash) {
            *slash = '\0';
            char sibling[4200];
            int sn = snprintf(sibling, sizeof(sibling), "%s/%s", self_path, default_bin);
            if (sn > 0 && (size_t)sn < sizeof(sibling)) {
                execl(sibling, sibling, (char *)NULL);
            }
        }
    }
    _exit(127);
}

static int handle_app_command(const char *app, const char *sock_env, const char *sock_name,
                              const char *bin_env, const char *default_bin,
                              const char *init_env_key, const char *act, const char *arg0) {
    if (strcmp(act, "open") != 0 && strcmp(act, "toggle") != 0 && strcmp(act, "close") != 0) {
        fprintf(stderr, "pale-flint-ctl: unknown %s action '%s' (expected open|toggle|close)\n",
                app, act);
        return 2;
    }

    char sock_path[512];
    const char *arg = arg0 ? arg0 : "";
    if (resolve_socket_path(sock_path, sizeof(sock_path), sock_env, sock_name)) {
        char payload[MAX_PAYLOAD];
        size_t plen = 0;
        const char *call_args[1] = { arg };
        int call_argc = strcmp(act, "close") == 0 ? 0 : 1;
        if (build_request_json(payload, sizeof(payload), &plen, app, act, call_args, call_argc)) {
            int rc = send_unix_command(sock_path, payload, plen, false);
            if (rc >= 0) {
                return rc;
            }
        }
    }

    if (strcmp(act, "close") == 0) {
        return 0;
    }

    return spawn_detached_app(bin_env, default_bin, init_env_key, arg);
}

static int handle_settings_command(const char *act, const char *arg0) {
    if (strcmp(act, "open") != 0 && strcmp(act, "toggle") != 0 && strcmp(act, "close") != 0) {
        fprintf(stderr, "pale-flint-ctl: unknown settings action '%s' (expected open|toggle|close)\n", act);
        return 2;
    }

    char sock_path[512];
    const char *arg = arg0 ? arg0 : "";
    char payload[MAX_PAYLOAD];
    size_t plen = 0;
    const char *call_args[1] = { arg };
    int call_argc = strcmp(act, "close") == 0 ? 0 : 1;
    bool has_payload = build_request_json(payload, sizeof(payload), &plen, "settings", act, call_args, call_argc);

    // 1. Prefer an already-running standalone pale-flint-settings socket if listening.
    if (has_payload && resolve_socket_path(sock_path, sizeof(sock_path),
                                           "PALE_FLINT_SETTINGS_SOCK", "pale-flint-settings.sock")) {
        int rc = send_unix_command(sock_path, payload, plen, false);
        if (rc >= 0) {
            return rc;
        }
    }

    // 2. Otherwise route to the live shell socket so SettingsWindow opens with all 26 live services.
    const char *ext_env = getenv("PALE_FLINT_SETTINGS_EXTERNAL");
    bool force_external = (ext_env && strcmp(ext_env, "1") == 0);
    if (!force_external && has_payload &&
        resolve_socket_path(sock_path, sizeof(sock_path), "PALE_FLINT_SOCK", "pale-flint.sock")) {
        int rc = send_unix_command(sock_path, payload, plen, false);
        if (rc >= 0) {
            return rc;
        }
    }

    if (strcmp(act, "close") == 0) {
        return 0;
    }

    // 3. Fallback when no shell is running: spawn standalone pale-flint-settings.
    return spawn_detached_app("PALE_FLINT_SETTINGS_BIN", "pale-flint-settings",
                              "PALE_FLINT_SETTINGS_INITIAL_PAGE", arg);
}

int main(int argc, char **argv) {
    if (argc < 2 || strcmp(argv[1], "-h") == 0 || strcmp(argv[1], "--help") == 0) {
        usage(stdout);
        return 0;
    }

    const char *target = argv[1];
    if (strcmp(target, "slide-over") == 0) {
        target = "slideover";
    }

    const char *action = NULL;
    int arg_start = 3;

    if (strcmp(target, "lock-peek") == 0) {
        target = "lock";
        action = "peek";
        arg_start = 2;
    } else if (strcmp(target, "wake") == 0) {
        target = "sleep";
        action = "userWake";
        arg_start = 2;
    } else {
        if (argc < 3) {
            fprintf(stderr, "pale-flint-ctl: missing action for target '%s'\n", target);
            usage(stderr);
            return 2;
        }
        action = argv[2];
    }

    int rem_argc = argc - arg_start;
    if (rem_argc < 0) rem_argc = 0;

    if (strcmp(target, "sysmon") == 0) {
        return handle_app_command(
            "sysmon", "PALE_FLINT_SYSMON_SOCK", "pale-flint-sysmon.sock",
            "PALE_FLINT_SYSMON_BIN", "pale-flint-sysmon",
            "PALE_FLINT_SYSMON_INITIAL_TAB",
            action, rem_argc > 0 ? argv[arg_start] : "");
    }
    if (strcmp(target, "files") == 0) {
        return handle_app_command(
            "files", "PALE_FLINT_FILES_SOCK", "pale-flint-files.sock",
            "PALE_FLINT_FILES_BIN", "pale-flint-files",
            "PALE_FLINT_FILES_INITIAL_PATH",
            action, rem_argc > 0 ? argv[arg_start] : "");
    }
    if (strcmp(target, "settings") == 0) {
        return handle_settings_command(action, rem_argc > 0 ? argv[arg_start] : "");
    }

    const char *out_args[MAX_ARGS];
    int out_argc = 0;
    char joined_note[MAX_PAYLOAD];

    if (strcmp(target, "audio") == 0 && strcmp(action, "mic-mute") == 0) {
        action = "micMute";
    } else if (strcmp(target, "switcher") == 0 && strcmp(action, "mru-next") == 0) {
        action = "mruNext";
    } else if (strcmp(target, "switcher") == 0 && strcmp(action, "mru-prev") == 0) {
        action = "mruPrev";
    } else if (strcmp(target, "window") == 0 && strcmp(action, "split-ratio") == 0) {
        action = "splitRatio";
        if (rem_argc == 0) out_args[out_argc++] = "cycle";
    } else if (strcmp(target, "window") == 0 && strcmp(action, "split-swap") == 0) {
        action = "splitSwap";
    } else if (strcmp(target, "window") == 0 && strcmp(action, "snap-corner") == 0) {
        action = "snapCorner";
        if (rem_argc == 0) out_args[out_argc++] = "next";
    } else if (strcmp(target, "window") == 0 && strcmp(action, "preview") == 0) {
        if (rem_argc == 0) out_args[out_argc++] = "maximize";
    } else if (strcmp(target, "panel") == 0 && strcmp(action, "open") == 0 && rem_argc == 1) {
        out_args[out_argc++] = argv[arg_start];
        out_args[out_argc++] = "";
        rem_argc = 0;
    } else if (strcmp(target, "launcher") == 0 && strcmp(action, "open") == 0) {
        if (rem_argc == 0) out_args[out_argc++] = "apps";
    } else if (strcmp(target, "tablet") == 0 && strcmp(action, "mode") == 0) {
        if (rem_argc == 0) out_args[out_argc++] = "toggle";
    } else if (strcmp(target, "tablet") == 0 && strcmp(action, "game-mode") == 0) {
        action = "gameMode";
        if (rem_argc == 0) out_args[out_argc++] = "toggle";
    } else if (strcmp(target, "screenshot") == 0 && strcmp(action, "preview-dismiss") == 0) {
        action = "previewDismiss";
    } else if (strcmp(target, "slideover") == 0 &&
               (strcmp(action, "attach") == 0 || strcmp(action, "detach") == 0)) {
        if (rem_argc == 0) out_args[out_argc++] = "";
    } else if (strcmp(target, "slideover") == 0 && strcmp(action, "edge") == 0) {
        if (rem_argc == 0) out_args[out_argc++] = "toggle";
    } else if (strcmp(target, "slideover") == 0 && strcmp(action, "edge-swipe") == 0) {
        action = "edgeSwipe";
        if (rem_argc == 0) out_args[out_argc++] = "";
    } else if (strcmp(target, "gesture") == 0 && strcmp(action, "swipe-h") == 0) {
        action = "swipeH";
        if (rem_argc == 0) out_args[out_argc++] = "next";
    } else if (strcmp(target, "gesture") == 0 && strcmp(action, "home-3f") == 0) {
        action = "home3f";
    } else if (strcmp(target, "note") == 0 && strcmp(action, "append") == 0) {
        size_t jlen = 0;
        joined_note[0] = '\0';
        for (int i = 0; i < rem_argc; i++) {
            if (i > 0) buf_append(joined_note, sizeof(joined_note), &jlen, " ", 1);
            buf_append_str(joined_note, sizeof(joined_note), &jlen, argv[arg_start + i]);
        }
        out_args[out_argc++] = joined_note;
        rem_argc = 0;
    } else if (strcmp(target, "display") == 0 && strcmp(action, "hz") == 0) {
        if (rem_argc == 0) out_args[out_argc++] = "cycle";
    } else if (strcmp(target, "display") == 0 && strcmp(action, "extra-dim") == 0) {
        action = "extraDim";
        if (rem_argc == 0) {
            out_args[out_argc++] = "toggle";
            out_args[out_argc++] = "";
        } else if (rem_argc == 1) {
            out_args[out_argc++] = argv[arg_start];
            out_args[out_argc++] = "";
            rem_argc = 0;
        }
    } else if (strcmp(target, "power") == 0 && strcmp(action, "charge-limit") == 0) {
        action = "chargeLimit";
        if (rem_argc == 0) {
            out_args[out_argc++] = "toggle";
            out_args[out_argc++] = "";
        } else if (rem_argc == 1) {
            out_args[out_argc++] = argv[arg_start];
            out_args[out_argc++] = "";
            rem_argc = 0;
        }
    } else if (strcmp(target, "lock") == 0 && strcmp(action, "peek") == 0) {
        if (rem_argc == 0) out_args[out_argc++] = "";
    } else if (strcmp(target, "sleep") == 0 && strcmp(action, "user-wake") == 0) {
        action = "userWake";
    }

    for (int i = 0; i < rem_argc && out_argc < MAX_ARGS; i++) {
        out_args[out_argc++] = argv[arg_start + i];
    }

    char payload[MAX_PAYLOAD];
    size_t plen = 0;
    if (!build_request_json(payload, sizeof(payload), &plen, target, action, out_args, out_argc)) {
        fprintf(stderr, "pale-flint-ctl: request too large\n");
        return 1;
    }

    bool is_debug = (strcmp(target, "debug") == 0);
    char sock_path[512];
    if (resolve_socket_path(sock_path, sizeof(sock_path), "PALE_FLINT_SOCK", "pale-flint.sock")) {
        int rc = send_unix_command(sock_path, payload, plen, is_debug);
        if (rc >= 0) {
            return rc;
        }
    }

    if (is_debug) {
        fprintf(stderr, "pale-flint-ctl: shell socket unavailable for debug command\n");
        return 1;
    }

    const char *no_fb = getenv("PALE_FLINT_NO_FALLBACK");
    if (no_fb && no_fb[0] == '1') {
        fprintf(stderr, "pale-flint-ctl: shell socket unavailable\n");
        return 1;
    }

    return exec_qs_fallback(target, action, out_args, out_argc);
}

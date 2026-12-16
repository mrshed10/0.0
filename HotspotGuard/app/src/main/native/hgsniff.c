/*
 * hgsniff — tiny root helper for "حارس الشبكة" (Hotspot Guard).
 *
 *   hgsniff sniff <iface>...    Read-only passive sniffer. Opens one AF_PACKET raw socket per
 *                               <iface> (up to 8, e.g. wlan0 eth0) with a classic BPF filter that only lets through:
 *                                 - UDP dst port 53   (DNS queries)          -> "D" lines
 *                                 - UDP dst port 67   (DHCP requests, IPv4)  -> "H" lines (hostname)
 *                                 - TCP dst port 443 carrying payload        -> "S" lines (TLS SNI)
 *                               It never transmits, never sets PACKET_MR_PROMISC, never touches
 *                               iptables/tc/eBPF, so it cannot interfere with forwarding or with
 *                               any other firewall (e.g. SocialGate).
 *                               Output (tab separated, one per line, stdout):
 *                                 D <mac> <src_ip> <qname>
 *                                 S <mac> <src_ip> <sni>
 *                                 H <mac> <ip> <hostname> <vendor_class>
 *                                 .                      (heartbeat every 5 s)
 *
 *   hgsniff ctkill <addr>...    Delete conntrack entries whose original src or dst is one of the
 *                               given IPv4/IPv6 addresses (via ctnetlink), so that an existing
 *                               (possibly offloaded) connection of a just-blocked client is cut
 *                               immediately. Only entries of those addresses are touched.
 *
 *   hgsniff version
 */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <linux/filter.h>
#include <linux/if_ether.h>
#include <linux/if_packet.h>
#include <linux/netfilter/nfnetlink.h>
#include <linux/netfilter/nfnetlink_conntrack.h>
#include <linux/netlink.h>
#include <net/if.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <poll.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

#define HG_VERSION "1.2.0"

/* ------------------------------------------------------------------------------------------ */
/* BPF filter (Ethernet frames).                                                               */
/* ------------------------------------------------------------------------------------------ */
/*  0 ldh [12]                    ethertype
 *  1 jeq 0x0800  -> 3  else 2
 *  2 jeq 0x86dd  -> 23 else DROP
 *  3 ldh [20]                    v4 flags/frag
 *  4 jset 0x1fff -> DROP else 5
 *  5 ldb [23]                    v4 proto
 *  6 jeq 17 -> 8  else 7
 *  7 jeq 6  -> 12 else DROP
 *  8 ldxb 4*([14]&0xf)           X = ihl
 *  9 ldh [x+16]                  udp dport
 * 10 jeq 53 -> ACCEPT else 11
 * 11 jeq 67 -> ACCEPT else DROP
 * 12 ldxb 4*([14]&0xf)
 * 13 ldh [x+16]                  tcp dport
 * 14 jeq 443 -> 15 else DROP
 * 15 ldb [x+26]                  tcp data offset byte
 * 16 and 0xf0
 * 17 rsh 2                       A = tcp hdr len
 * 18 add x                       A = ihl + thl
 * 19 tax
 * 20 ldh [16]                    ip total length
 * 21 sub x                       A = tcp payload len
 * 22 jgt 0 -> ACCEPT else DROP
 * 23 ldb [20]                    v6 next header
 * 24 jeq 17 -> 26 else 25
 * 25 jeq 6  -> 28 else DROP
 * 26 ldh [56]                    udp dport (14+40+2)
 * 27 jeq 53 -> ACCEPT else DROP
 * 28 ldh [56]                    tcp dport
 * 29 jeq 443 -> 30 else DROP
 * 30 ldb [66]                    tcp data offset byte (14+40+12)
 * 31 and 0xf0
 * 32 rsh 2
 * 33 tax                         X = thl
 * 34 ldh [18]                    v6 payload length
 * 35 sub x
 * 36 jgt 0 -> ACCEPT else DROP
 * 37 ACCEPT: ret 0x40000
 * 38 DROP:   ret 0
 */
#define J(target, pc) ((uint8_t)((target) - ((pc) + 1)))
#define ACC 37
#define DRP 38
static struct sock_filter g_filter[] = {
    /* 0 */ BPF_STMT(BPF_LD | BPF_H | BPF_ABS, 12),
    /* 1 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 0x0800, J(3, 1), J(2, 1)),
    /* 2 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 0x86dd, J(23, 2), J(DRP, 2)),
    /* 3 */ BPF_STMT(BPF_LD | BPF_H | BPF_ABS, 20),
    /* 4 */ BPF_JUMP(BPF_JMP | BPF_JSET | BPF_K, 0x1fff, J(DRP, 4), J(5, 4)),
    /* 5 */ BPF_STMT(BPF_LD | BPF_B | BPF_ABS, 23),
    /* 6 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 17, J(8, 6), J(7, 6)),
    /* 7 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 6, J(12, 7), J(DRP, 7)),
    /* 8 */ BPF_STMT(BPF_LDX | BPF_B | BPF_MSH, 14),
    /* 9 */ BPF_STMT(BPF_LD | BPF_H | BPF_IND, 16),
    /*10 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 53, J(ACC, 10), J(11, 10)),
    /*11 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 67, J(ACC, 11), J(DRP, 11)),
    /*12 */ BPF_STMT(BPF_LDX | BPF_B | BPF_MSH, 14),
    /*13 */ BPF_STMT(BPF_LD | BPF_H | BPF_IND, 16),
    /*14 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 443, J(15, 14), J(DRP, 14)),
    /*15 */ BPF_STMT(BPF_LD | BPF_B | BPF_IND, 26),
    /*16 */ BPF_STMT(BPF_ALU | BPF_AND | BPF_K, 0xf0),
    /*17 */ BPF_STMT(BPF_ALU | BPF_RSH | BPF_K, 2),
    /*18 */ BPF_STMT(BPF_ALU | BPF_ADD | BPF_X, 0),
    /*19 */ BPF_STMT(BPF_MISC | BPF_TAX, 0),
    /*20 */ BPF_STMT(BPF_LD | BPF_H | BPF_ABS, 16),
    /*21 */ BPF_STMT(BPF_ALU | BPF_SUB | BPF_X, 0),
    /*22 */ BPF_JUMP(BPF_JMP | BPF_JGT | BPF_K, 0, J(ACC, 22), J(DRP, 22)),
    /*23 */ BPF_STMT(BPF_LD | BPF_B | BPF_ABS, 20),
    /*24 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 17, J(26, 24), J(25, 24)),
    /*25 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 6, J(28, 25), J(DRP, 25)),
    /*26 */ BPF_STMT(BPF_LD | BPF_H | BPF_ABS, 56),
    /*27 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 53, J(ACC, 27), J(DRP, 27)),
    /*28 */ BPF_STMT(BPF_LD | BPF_H | BPF_ABS, 56),
    /*29 */ BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 443, J(30, 29), J(DRP, 29)),
    /*30 */ BPF_STMT(BPF_LD | BPF_B | BPF_ABS, 66),
    /*31 */ BPF_STMT(BPF_ALU | BPF_AND | BPF_K, 0xf0),
    /*32 */ BPF_STMT(BPF_ALU | BPF_RSH | BPF_K, 2),
    /*33 */ BPF_STMT(BPF_MISC | BPF_TAX, 0),
    /*34 */ BPF_STMT(BPF_LD | BPF_H | BPF_ABS, 18),
    /*35 */ BPF_STMT(BPF_ALU | BPF_SUB | BPF_X, 0),
    /*36 */ BPF_JUMP(BPF_JMP | BPF_JGT | BPF_K, 0, J(ACC, 36), J(DRP, 36)),
    /*37 */ BPF_STMT(BPF_RET | BPF_K, 0x40000),
    /*38 */ BPF_STMT(BPF_RET | BPF_K, 0),
};

/* ------------------------------------------------------------------------------------------ */
/* Helpers                                                                                     */
/* ------------------------------------------------------------------------------------------ */
static inline uint16_t rd16(const uint8_t *p) { return (uint16_t)((p[0] << 8) | p[1]); }
static inline uint32_t rd32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3];
}

static void fmt_mac(const uint8_t *m, char *out) {
    snprintf(out, 18, "%02x:%02x:%02x:%02x:%02x:%02x", m[0], m[1], m[2], m[3], m[4], m[5]);
}

/* Domain names: lowercase [a-z0-9-_.], strip trailing dot. Returns 0 if invalid. */
static int clean_domain(char *s) {
    size_t n = strlen(s);
    if (n == 0 || n > 253) return 0;
    if (s[n - 1] == '.') s[--n] = 0;
    if (n == 0) return 0;
    for (size_t i = 0; i < n; i++) {
        unsigned char c = (unsigned char)s[i];
        c = (unsigned char)tolower(c);
        if (!(isalnum(c) || c == '-' || c == '_' || c == '.')) return 0;
        s[i] = (char)c;
    }
    return 1;
}

/* Free text (hostname / vendor): keep printable ASCII except tab, cap length. */
static void clean_text(const uint8_t *src, size_t n, char *out, size_t outsz) {
    size_t j = 0;
    for (size_t i = 0; i < n && j + 1 < outsz; i++) {
        uint8_t c = src[i];
        if (c == 0) break;
        if (c >= 0x20 && c < 0x7f && c != '\t') out[j++] = (char)c;
        else if (c >= 0x80) out[j++] = '?';
    }
    out[j] = 0;
}

static void emit(char kind, const uint8_t *mac, const char *ip, const char *a, const char *b) {
    char m[18];
    fmt_mac(mac, m);
    if (b)
        printf("%c\t%s\t%s\t%s\t%s\n", kind, m, ip, a, b);
    else
        printf("%c\t%s\t%s\t%s\n", kind, m, ip, a);
    fflush(stdout); /* SIGPIPE terminates us when the app closes the pipe */
}

/* ------------------------------------------------------------------------------------------ */
/* DNS                                                                                         */
/* ------------------------------------------------------------------------------------------ */
static void handle_dns(const uint8_t *p, size_t n, const uint8_t *mac, const char *ip) {
    if (n < 17) return;
    if (p[2] & 0x80) return;              /* response */
    if ((p[2] >> 3) & 0x0f) return;       /* opcode != QUERY */
    if (rd16(p + 4) < 1) return;          /* qdcount */
    char name[256];
    size_t off = 12, j = 0;
    for (;;) {
        if (off >= n) return;
        uint8_t l = p[off++];
        if (l == 0) break;
        if (l & 0xc0) return;             /* no compression expected in a question */
        if (off + l > n || j + l + 1 >= sizeof(name)) return;
        if (j) name[j++] = '.';
        memcpy(name + j, p + off, l);
        j += l;
        off += l;
    }
    name[j] = 0;
    if (off + 2 > n) return;
    uint16_t qtype = rd16(p + off);
    if (qtype == 12) return;              /* PTR: reverse lookups are local chatter */
    if (!clean_domain(name)) return;
    emit('D', mac, ip, name, NULL);
}

/* ------------------------------------------------------------------------------------------ */
/* DHCP (client -> server, IPv4)                                                               */
/* ------------------------------------------------------------------------------------------ */
static void handle_dhcp(const uint8_t *p, size_t n) {
    if (n < 240) return;
    if (p[0] != 1 || p[1] != 1 || p[2] != 6) return; /* BOOTREQUEST, ethernet */
    if (rd32(p + 236) != 0x63825363) return;
    const uint8_t *chaddr = p + 28;
    uint32_t ip = rd32(p + 12); /* ciaddr */
    char host[96] = "", vendor[96] = "";
    size_t off = 240;
    while (off < n) {
        uint8_t code = p[off++];
        if (code == 0) continue;
        if (code == 255) break;
        if (off >= n) break;
        uint8_t len = p[off++];
        if (off + len > n) break;
        if (code == 12) clean_text(p + off, len, host, sizeof host);
        else if (code == 60) clean_text(p + off, len, vendor, sizeof vendor);
        else if (code == 50 && len == 4 && ip == 0) ip = rd32(p + off);
        off += len;
    }
    if (!host[0] && !vendor[0]) return;
    char ips[INET_ADDRSTRLEN] = "-";
    if (ip) {
        struct in_addr a = {.s_addr = htonl(ip)};
        inet_ntop(AF_INET, &a, ips, sizeof ips);
    }
    emit('H', chaddr, ips, host[0] ? host : "-", vendor[0] ? vendor : "-");
}

/* ------------------------------------------------------------------------------------------ */
/* TLS ClientHello SNI (with small reassembly for ClientHellos spanning several segments)      */
/* ------------------------------------------------------------------------------------------ */
/* returns 1 found (out filled), 0 not present / not parsable, -1 need more data */
static int tls_sni(const uint8_t *p, size_t n, char *out, size_t outsz) {
    if (n < 6) return -1;
    if (p[0] != 0x16 || p[1] != 0x03 || p[5] != 0x01) return 0;
    size_t rec_end = 5 + (size_t)rd16(p + 3);
    size_t lim = n < rec_end ? n : rec_end;
    size_t off = 9 + 2 + 32;              /* hs hdr(4) + version + random */
#define NEED(k) do { if (off + (k) > lim) return (lim < rec_end) ? -1 : 0; } while (0)
    NEED(1); off += 1 + p[off];           /* session id */
    NEED(2); off += 2 + rd16(p + off);    /* cipher suites */
    NEED(1); off += 1 + p[off];           /* compression */
    NEED(2);
    size_t ext_end = off + 2 + rd16(p + off);
    off += 2;
    while (off < ext_end) {
        NEED(4);
        uint16_t type = rd16(p + off), len = rd16(p + off + 2);
        off += 4;
        if (type == 0) {
            NEED(len);
            if (len < 5) return 0;
            size_t q = off + 2;
            if (p[q] != 0) return 0;      /* host_name */
            size_t nl = rd16(p + q + 1);
            if (q + 3 + nl > off + len || nl == 0 || nl >= outsz) return 0;
            memcpy(out, p + q + 3, nl);
            out[nl] = 0;
            return 1;
        }
        off += len;
    }
#undef NEED
    return 0;
}

#define NFLOWS 32
#define FLOWBUF 6144
struct flow {
    int used;
    uint8_t key[36];      /* src(16) dst(16) sport(2) dport(2) */
    uint32_t next_seq;
    size_t len;
    time_t t;
    uint8_t data[FLOWBUF];
};
static struct flow g_flows[NFLOWS];

static struct flow *flow_find(const uint8_t *key) {
    for (int i = 0; i < NFLOWS; i++)
        if (g_flows[i].used && !memcmp(g_flows[i].key, key, sizeof g_flows[i].key)) return &g_flows[i];
    return NULL;
}

static struct flow *flow_alloc(void) {
    time_t now = time(NULL);
    struct flow *best = &g_flows[0];
    for (int i = 0; i < NFLOWS; i++) {
        if (!g_flows[i].used || now - g_flows[i].t > 3) return &g_flows[i];
        if (g_flows[i].t < best->t) best = &g_flows[i];
    }
    return best;
}

static void handle_tls(const uint8_t *key, uint32_t seq, const uint8_t *pl, size_t plen,
                       const uint8_t *mac, const char *ip) {
    char sni[256];
    struct flow *f = flow_find(key);
    if (f) {
        if (seq != f->next_seq) {         /* out of order / retransmit: give up on this one */
            if (seq + plen == f->next_seq) return;
            f->used = 0;
            return;
        }
        size_t take = plen;
        if (f->len + take > FLOWBUF) take = FLOWBUF - f->len;
        memcpy(f->data + f->len, pl, take);
        f->len += take;
        f->next_seq = seq + (uint32_t)plen;
        f->t = time(NULL);
        int r = tls_sni(f->data, f->len, sni, sizeof sni);
        if (r == 1 && clean_domain(sni)) emit('S', mac, ip, sni, NULL);
        if (r != -1 || f->len >= FLOWBUF) f->used = 0;
        return;
    }
    if (plen < 6 || pl[0] != 0x16 || pl[5] != 0x01) return;
    int r = tls_sni(pl, plen, sni, sizeof sni);
    if (r == 1) {
        if (clean_domain(sni)) emit('S', mac, ip, sni, NULL);
        return;
    }
    if (r == 0) return;
    f = flow_alloc();
    f->used = 1;
    memcpy(f->key, key, sizeof f->key);
    f->len = plen > FLOWBUF ? FLOWBUF : plen;
    memcpy(f->data, pl, f->len);
    f->next_seq = seq + (uint32_t)plen;
    f->t = time(NULL);
}

/* ------------------------------------------------------------------------------------------ */
/* Packet dispatch                                                                             */
/* ------------------------------------------------------------------------------------------ */
static void handle_frame(const uint8_t *b, size_t n) {
    if (n < 14) return;
    const uint8_t *mac = b + 6;
    uint16_t et = rd16(b + 12);
    const uint8_t *l3 = b + 14;
    size_t l3n = n - 14;
    char ip[INET6_ADDRSTRLEN];
    uint8_t key[36];
    memset(key, 0, sizeof key);
    const uint8_t *l4;
    size_t l4n;
    uint8_t proto;

    if (et == 0x0800) {
        if (l3n < 20) return;
        size_t ihl = (size_t)(l3[0] & 0x0f) * 4;
        size_t tot = rd16(l3 + 2);
        if (ihl < 20 || tot < ihl || tot > l3n) return;
        proto = l3[9];
        inet_ntop(AF_INET, l3 + 12, ip, sizeof ip);
        memcpy(key, l3 + 12, 4);
        memcpy(key + 16, l3 + 16, 4);
        l4 = l3 + ihl;
        l4n = tot - ihl;
    } else if (et == 0x86dd) {
        if (l3n < 40) return;
        size_t plen = rd16(l3 + 4);
        if (40 + plen > l3n) return;
        proto = l3[6];
        inet_ntop(AF_INET6, l3 + 8, ip, sizeof ip);
        memcpy(key, l3 + 8, 16);
        memcpy(key + 16, l3 + 24, 16);
        l4 = l3 + 40;
        l4n = plen;
    } else {
        return;
    }

    if (proto == 17) {
        if (l4n < 8) return;
        uint16_t dport = rd16(l4 + 2);
        size_t ulen = rd16(l4 + 4);
        if (ulen < 8 || ulen > l4n) ulen = l4n;
        if (dport == 53) handle_dns(l4 + 8, ulen - 8, mac, ip);
        else if (dport == 67 && et == 0x0800) handle_dhcp(l4 + 8, ulen - 8);
    } else if (proto == 6) {
        if (l4n < 20) return;
        size_t thl = (size_t)(l4[12] >> 4) * 4;
        if (thl < 20 || thl > l4n) return;
        if (rd16(l4 + 2) != 443) return;
        memcpy(key + 32, l4, 4); /* sport, dport */
        handle_tls(key, rd32(l4 + 4), l4 + thl, l4n - thl, mac, ip);
    }
}

#define MAX_IFACES 8

static int do_sniff(int n, char **names) {
    if (n > MAX_IFACES) n = MAX_IFACES;
    struct pollfd pfd[MAX_IFACES];
    unsigned idx[MAX_IFACES];
    for (int k = 0; k < n; k++) {
        idx[k] = if_nametoindex(names[k]);
        if (!idx[k]) { fprintf(stderr, "hgsniff: no such interface %s\n", names[k]); return 2; }
        /* protocol 0: receive nothing until the filter is attached and we bind */
        int fd = socket(AF_PACKET, SOCK_RAW | SOCK_CLOEXEC | SOCK_NONBLOCK, 0);
        if (fd < 0) { perror("hgsniff: socket"); return 3; }
        struct sock_fprog prog = { .len = sizeof(g_filter) / sizeof(g_filter[0]), .filter = g_filter };
        if (setsockopt(fd, SOL_SOCKET, SO_ATTACH_FILTER, &prog, sizeof prog) < 0) {
            perror("hgsniff: SO_ATTACH_FILTER"); return 3;
        }
        struct sockaddr_ll sll = { .sll_family = AF_PACKET, .sll_protocol = htons(ETH_P_ALL),
                                   .sll_ifindex = (int)idx[k] };
        if (bind(fd, (struct sockaddr *)&sll, sizeof sll) < 0) { perror("hgsniff: bind"); return 3; }
        int rcvbuf = 1 << 20;
        setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &rcvbuf, sizeof rcvbuf);
        pfd[k].fd = fd;
        pfd[k].events = POLLIN;
        printf("READY\t%s\t%u\n", names[k], idx[k]);
    }
    fflush(stdout);

    static uint8_t buf[65536];
    time_t last_hb = time(NULL);
    for (;;) {
        int pr = poll(pfd, (nfds_t)n, 5000);
        time_t now = time(NULL);
        if (now - last_hb >= 5) {
            last_hb = now;
            for (int k = 0; k < n; k++)
                if (if_nametoindex(names[k]) != idx[k]) { fprintf(stderr, "hgsniff: iface gone %s\n", names[k]); return 4; }
            printf(".\n");
            fflush(stdout);
        }
        if (pr <= 0) continue;
        for (int k = 0; k < n; k++) {
            if (pfd[k].revents & (POLLERR | POLLHUP | POLLNVAL)) {
                fprintf(stderr, "hgsniff: socket error on %s\n", names[k]); return 4;
            }
            if (!(pfd[k].revents & POLLIN)) continue;
            for (int burst = 0; burst < 64; burst++) {
                struct sockaddr_ll from;
                socklen_t fl = sizeof from;
                ssize_t r = recvfrom(pfd[k].fd, buf, sizeof buf, 0, (struct sockaddr *)&from, &fl);
                if (r < 0) {
                    if (errno == ENETDOWN || errno == ENXIO || errno == ENODEV) { perror("hgsniff"); return 4; }
                    break; /* EAGAIN / EINTR */
                }
                if (from.sll_pkttype == PACKET_OUTGOING) continue; /* only client -> phone traffic */
                handle_frame(buf, (size_t)r);
            }
        }
    }
}

/* ------------------------------------------------------------------------------------------ */
/* conntrack kill (ctnetlink)                                                                  */
/* ------------------------------------------------------------------------------------------ */
struct target { int fam; uint8_t a[16]; };

static const struct nlattr *nla_find(const uint8_t *p, size_t n, uint16_t type) {
    size_t off = 0;
    while (off + NLA_HDRLEN <= n) {
        const struct nlattr *a = (const struct nlattr *)(p + off);
        if (a->nla_len < NLA_HDRLEN || off + a->nla_len > n) return NULL;
        if ((a->nla_type & NLA_TYPE_MASK) == type) return a;
        off += NLA_ALIGN(a->nla_len);
    }
    return NULL;
}
#define NLA_DATA(a) ((const uint8_t *)(a) + NLA_HDRLEN)
#define NLA_PLEN(a) ((size_t)(a)->nla_len - NLA_HDRLEN)

static int ct_matches(const struct nlattr *tuple, int fam, const struct target *t, int nt) {
    const struct nlattr *ipn = nla_find(NLA_DATA(tuple), NLA_PLEN(tuple), CTA_TUPLE_IP);
    if (!ipn) return 0;
    int alen = fam == AF_INET ? 4 : 16;
    uint16_t ts = fam == AF_INET ? CTA_IP_V4_SRC : CTA_IP_V6_SRC;
    uint16_t td = fam == AF_INET ? CTA_IP_V4_DST : CTA_IP_V6_DST;
    const struct nlattr *s = nla_find(NLA_DATA(ipn), NLA_PLEN(ipn), ts);
    const struct nlattr *d = nla_find(NLA_DATA(ipn), NLA_PLEN(ipn), td);
    for (int i = 0; i < nt; i++) {
        if (t[i].fam != fam) continue;
        if (s && NLA_PLEN(s) == (size_t)alen && !memcmp(NLA_DATA(s), t[i].a, alen)) return 1;
        if (d && NLA_PLEN(d) == (size_t)alen && !memcmp(NLA_DATA(d), t[i].a, alen)) return 1;
    }
    return 0;
}

static int ct_kill_family(int fam, const struct target *t, int nt) {
    int fd = socket(AF_NETLINK, SOCK_RAW | SOCK_CLOEXEC, NETLINK_NETFILTER);
    if (fd < 0) { perror("hgsniff: netlink"); return -1; }
    struct sockaddr_nl sa = { .nl_family = AF_NETLINK };
    if (bind(fd, (struct sockaddr *)&sa, sizeof sa) < 0) { close(fd); return -1; }
    struct timeval tv = { .tv_sec = 3 };
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);

    struct { struct nlmsghdr nh; struct nfgenmsg nf; } req;
    memset(&req, 0, sizeof req);
    req.nh.nlmsg_len = sizeof req;
    req.nh.nlmsg_type = (NFNL_SUBSYS_CTNETLINK << 8) | IPCTNL_MSG_CT_GET;
    req.nh.nlmsg_flags = NLM_F_REQUEST | NLM_F_DUMP;
    req.nh.nlmsg_seq = 1;
    req.nf.nfgen_family = (uint8_t)fam;
    req.nf.version = NFNETLINK_V0;
    if (send(fd, &req, sizeof req, 0) < 0) { close(fd); return -1; }

    /* collect matching ORIG tuples (+zone) as raw attributes */
    size_t cap = 1 << 16, used = 0;
    uint8_t *store = malloc(cap);
    int nmatch = 0, done = 0;
    static uint8_t buf[1 << 16];
    while (!done) {
        ssize_t r = recv(fd, buf, sizeof buf, 0);
        if (r <= 0) break;
        for (struct nlmsghdr *nh = (struct nlmsghdr *)buf; NLMSG_OK(nh, (size_t)r); nh = NLMSG_NEXT(nh, r)) {
            if (nh->nlmsg_type == NLMSG_DONE || nh->nlmsg_type == NLMSG_ERROR) { done = 1; break; }
            const uint8_t *attrs = (const uint8_t *)NLMSG_DATA(nh) + NLMSG_ALIGN(sizeof(struct nfgenmsg));
            size_t alen = nh->nlmsg_len - NLMSG_LENGTH(sizeof(struct nfgenmsg));
            const struct nlattr *orig = nla_find(attrs, alen, CTA_TUPLE_ORIG);
            if (!orig || !ct_matches(orig, fam, t, nt)) continue;
            const struct nlattr *zone = nla_find(attrs, alen, CTA_ZONE);
            size_t need = sizeof(uint32_t) + NLA_ALIGN(orig->nla_len) + (zone ? NLA_ALIGN(zone->nla_len) : 0);
            if (used + need > cap) {
                cap = (used + need) * 2;
                uint8_t *ns = realloc(store, cap);
                if (!ns) break;
                store = ns;
            }
            uint32_t rec = (uint32_t)(need - sizeof(uint32_t));
            memcpy(store + used, &rec, sizeof rec);
            uint8_t *dst = store + used + sizeof rec;
            memset(dst, 0, rec);
            memcpy(dst, orig, orig->nla_len);
            if (zone) memcpy(dst + NLA_ALIGN(orig->nla_len), zone, zone->nla_len);
            used += need;
            nmatch++;
        }
    }

    int killed = 0;
    size_t off = 0;
    uint32_t seq = 100;
    while (off < used) {
        uint32_t rec;
        memcpy(&rec, store + off, sizeof rec);
        uint8_t msg[1024];
        size_t hl = NLMSG_LENGTH(sizeof(struct nfgenmsg));
        if (hl + rec > sizeof msg) { off += sizeof rec + rec; continue; }
        memset(msg, 0, sizeof msg);
        struct nlmsghdr *nh = (struct nlmsghdr *)msg;
        nh->nlmsg_len = (uint32_t)(hl + rec);
        nh->nlmsg_type = (NFNL_SUBSYS_CTNETLINK << 8) | IPCTNL_MSG_CT_DELETE;
        nh->nlmsg_flags = NLM_F_REQUEST | NLM_F_ACK;
        nh->nlmsg_seq = ++seq;
        struct nfgenmsg *nf = (struct nfgenmsg *)NLMSG_DATA(nh);
        nf->nfgen_family = (uint8_t)fam;
        nf->version = NFNETLINK_V0;
        memcpy(msg + hl, store + off + sizeof rec, rec);
        if (send(fd, msg, nh->nlmsg_len, 0) > 0) {
            ssize_t r = recv(fd, buf, sizeof buf, 0);
            if (r > 0) {
                struct nlmsghdr *ah = (struct nlmsghdr *)buf;
                if (ah->nlmsg_type == NLMSG_ERROR) {
                    struct nlmsgerr *e = (struct nlmsgerr *)NLMSG_DATA(ah);
                    if (e->error == 0) killed++;
                }
            }
        }
        off += sizeof rec + rec;
    }
    free(store);
    close(fd);
    (void)nmatch;
    return killed;
}

static int do_ctkill(int argc, char **argv) {
    struct target t[64];
    int nt = 0;
    for (int i = 0; i < argc && nt < 64; i++) {
        if (inet_pton(AF_INET, argv[i], t[nt].a) == 1) { t[nt++].fam = AF_INET; continue; }
        if (inet_pton(AF_INET6, argv[i], t[nt].a) == 1) { t[nt++].fam = AF_INET6; continue; }
        fprintf(stderr, "hgsniff: bad address %s\n", argv[i]);
    }
    if (!nt) return 1;
    int k4 = ct_kill_family(AF_INET, t, nt);
    int k6 = ct_kill_family(AF_INET6, t, nt);
    printf("CTKILL\t%d\t%d\n", k4, k6);
    return (k4 < 0 && k6 < 0) ? 3 : 0;
}

int main(int argc, char **argv) {
    signal(SIGPIPE, SIG_DFL);
    if (argc >= 3 && !strcmp(argv[1], "sniff")) return do_sniff(argc - 2, argv + 2);
    if (argc >= 3 && !strcmp(argv[1], "ctkill")) return do_ctkill(argc - 2, argv + 2);
    if (argc >= 2 && !strcmp(argv[1], "version")) { printf("hgsniff %s\n", HG_VERSION); return 0; }
    fprintf(stderr, "usage: %s sniff <iface>... | ctkill <addr>... | version\n", argv[0]);
    return 1;
}

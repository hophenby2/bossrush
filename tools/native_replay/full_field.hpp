// 原版日文版的只读回放观测。只导出当帧几何和可见计时，绝不导出变换指令。
// 对应 th06 b67a1a2、th07 2694946、th08 55e4aad 的 BulletManager、Player 布局。
#include <cmath>
namespace field_capture {
#if NATIVE_GAME == 6
constexpr uintptr_t manager = 0x5a5ff8, player = 0x6ca628;
constexpr int count = 640, base = 0x5600, stride = 0x5c4, pos = 0x560, stateAt = 0x5be, ageAt = 0x5a4;
constexpr int lasers = 64, first = 0xec000, step = 0x270, origin = 0x220, inUse = 0x258;
#elif NATIVE_GAME == 7
constexpr uintptr_t manager = 0x62f958, player = 0x4bdad8;
constexpr int count = 1024, base = 16 * 0xb8c, stride = 0xd68, pos = 0xb8c, stateAt = 0xbfc, ageAt = 0xbd0;
constexpr int lasers = 64, first = base + (count + 1) * stride, step = 0x4ec, origin = 0x498, inUse = 0x4d4;
#else
constexpr uintptr_t manager = 0xf54e90, player = 0x17d5ef8;
constexpr int count = 1536, base = 0x1a880, stride = 0x10b8, pos = 0xd44, stateAt = 0xdb8, ageAt = 0xd94;
constexpr int lasers = 256, first = 0x660938, step = 0x59c, origin = 0x548, inUse = 0x584;
#endif
static FILE *data = nullptr, *indexFile = nullptr;
static int last[count + lasers]{}, generation[count + lasers]{}, stage = -1;
using Record = std::array<double, 20>;
static bool enabled() {
    static const bool on = []() {
        char value[8]{};
        return GetEnvironmentVariableA("NATIVE_REPLAY_SCENE", value, 8) && value[0] == '2';
    }();
    return on;
}
static double identity(int slot, int age) {
    if (!generation[slot] || last[slot] < 0 || age < last[slot])
        ++generation[slot];
    last[slot] = age;
    return generation[slot] * (count + lasers) + slot;
}
static void observe(const NativeFrame &f) {
    if (!enabled())
        return;
    if (!data) {
        data = fopen("native-scene.f64", "wb");
        indexFile = fopen("native-scene-frames.tsv", "wb");
        if (!data || !indexFile)
            ExitProcess(86);
        fprintf(indexFile, "stage\tcounter\tbullets\tpx\tpy\thalfx\thalfy\n");
    }
    if (stage != f.stage) {
        stage = f.stage;
        for (int &t : last)
            t = -1;
    }
    std::vector<Record> rows;
#if NATIVE_GAME == 8
    // ecldata4b Sub65：使魔落在底边后给出光柱的方向和点亮倒计时。
    // 只读当帧已显示的使魔，不从后续激光反推发射位置或随机角。
    if (f.stage == 4 && (f.flags & 1) && f.spell == 96) {
        for (int i = 0; i < 480; ++i) {
            const uintptr_t enemy = 0x577f20 + (i + 1) * 0x53d0, ctx = enemy + 0x7f8;
            if (!(at<unsigned>(enemy + 0x3324) & 1) || at<short>(ctx + 0x224) != 65)
                continue;
            const int age = at<int>(ctx + 12);
            const double x = at<float>(enemy + 0x2d88), y = at<float>(enemy + 0x2d8c);
            if (age < 120 || age > 180 || std::abs(y - 448.) > .01)
                continue;
            Record r{};
            r[0] = f.counter;
            r[1] = -1 - i;
            r[2] = 15;
            r[3] = 3;
            r[4] = x - 192.;
            r[5] = 224. - y;
            r[6] = 1200;
            r[7] = 4;
            r[8] = -at<float>(ctx + 0x38) * 180. / 3.141592653589793;
            r[12] = 3;
            r[14] = 15;  // 每帧延伸的半长
            r[16] = 181 - age;
            r[17] = 8 + 5;
            r[19] = r[16] + 40;
            rows.push_back(r);
        }
    }
#endif
    for (int i = 0; i < count; i++) {
        uintptr_t b = manager + base + i * stride;
        int state = at<unsigned short>(b + stateAt);
        bool active = state == 1;
#if NATIVE_GAME == 8
        // 原版发射特效和恢复判定前的显形弹。只在正在绘制的 VM 已有非零透明度时
        // 给出当前几何，不读发射时刻、隐身轨迹、变换指令或恢复后的速度。
        active = active && !at<unsigned char>(b + 0x10b4);
        const bool preview = !active && state >= 1 && state <= 4 &&
                             at<unsigned char>(b + (state - 1) * 0x2a4 + 0x1f3);
#else
        constexpr bool preview = false;
#endif
        if (!active && !preview) {
            last[i] = -1;
            continue;
        }
        Record r{};
        r[0] = f.counter;
        r[1] = identity(i, at<int>(b + ageAt));
        r[3] = 2;
        r[4] = at<float>(b + pos) - 192.;
        r[5] = 224. - at<float>(b + pos + 4);
        r[6] = at<float>(b + pos - 16) * .5;
        r[7] = at<float>(b + pos - 12) * .5;
        r[11] = active;
        // 实际位移由离线读取器按相邻观测求得，避免把内部目标速度当成实速。
        rows.push_back(r);
    }
    for (int i = 0; i < lasers; i++) {
        uintptr_t l = manager + first + i * step, b = l + origin, z = l + inUse;
        if (!at<int>(z)) {
            last[count + i] = -1;
            continue;
        }
        double a = at<float>(b + 12), begin = at<float>(b + 16), end = at<float>(b + 20);
        double len = end - begin, mid = (begin + end) * .5, width = at<float>(b + 28);
        int phase = at<unsigned char>(z + 20), t = at<int>(z + 12);
        int start = at<int>(z - 20), on = at<int>(z - 16), duration = at<int>(z - 12), off = at<int>(z - 4);
        if (phase > 2 || len <= 0 || width <= 0)
            continue;
        Record r{};
        r[0] = f.counter;
        r[1] = identity(count + i, phase * 100000 + t);
        r[3] = 3;
        r[4] = at<float>(b) - 192. + mid * std::cos(a);
        r[5] = 224. - at<float>(b + 4) - mid * std::sin(a);
        r[6] = len * ((NATIVE_GAME == 8 && begin > 0) ? .35 : .5);
        r[7] = width * .25;
        r[8] = -a * 180. / 3.141592653589793;
        int full = phase == 0 ? std::max(0, start - t) : 0;
        int until = phase == 2 ? off - t : full + duration + off - (phase == 1 ? t : 0);
        if (until <= 0)
            continue;
        // 预热和消失阶段非透明分支的短判定只在中点，整束另记到期时刻。
        bool shortPhase = phase != 1 && !(at<unsigned short>(z + 16) & 1);
        bool active = (phase != 0 || t >= on);
        if (phase == 2 && shortPhase) {
            int fade = at<int>(z - 8);
            r[6] = fade > 0 ? width * .25 * std::max(0., 1. - double(t) / fade) : 0;
        }
        if (phase == 0 && shortPhase && on < start) {
            Record m = r;
            m[2] = 1;
            m[6] = start ? std::max(1.2, width * std::max(t, on) / start) * .25 : 0;
            m[11] = active;
            m[12] = active ? 1 : 3;
            m[16] = std::max(0, on - t);
            m[17] = active ? 8 : 9;
            m[19] = full;
            if (full > 0)
                rows.push_back(m);
            active = false;
            on = start;
        }
        r[11] = active;
        r[12] = active ? 1 : 3;
        r[16] = active ? 0 : std::max(0, std::min(on, start) - t);
        r[17] = active ? 8 : 9;
        r[19] = until;
        rows.push_back(r);
    }
#if NATIVE_GAME == 6
    double hx = at<float>(player + 0x488), hy = at<float>(player + 0x48c);
#elif NATIVE_GAME == 7
    double hx = (at<float>(player + 0x954) - at<float>(player + 0x948)) * .5;
    double hy = (at<float>(player + 0x958) - at<float>(player + 0x94c)) * .5;
#else
    double hx = at<float>(player + 0x3d4), hy = at<float>(player + 0x3d8);
#endif
    double head[] = {double(f.counter), f.x, f.y, double(rows.size())};
    if (fwrite(head, sizeof(head), 1, data) != 1 ||
        fwrite(rows.data(), sizeof(Record), rows.size(), data) != rows.size())
        ExitProcess(89);
    fprintf(indexFile, "%d\t%d\t%u\t%.6f\t%.6f\t%.6f\t%.6f\n", stage, f.counter, unsigned(rows.size()), f.x,
            f.y, hx, hy);
    if (f.counter % 300 == 0 && (fflush(data) || fflush(indexFile)))
        ExitProcess(90);
}
static void finish() {
    if (data && (fclose(data) || fclose(indexFile)))
        ExitProcess(91);
}
} // namespace field_capture

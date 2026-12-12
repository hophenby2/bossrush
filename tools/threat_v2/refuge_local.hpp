// 编译期开关只用于同一算法的窗口对比。计时从已承诺输入结束后的第一个可控帧算起。
#ifndef REFUGE_HORIZON
#define REFUGE_HORIZON 48
#endif
#ifndef REFUGE_REFRESH
#define REFUGE_REFRESH 3
#endif
// 自机附近的安全区。每行一个位掩码，每位一个游戏坐标，1代表可站。
// 原版几何仍用于事后核对；这里的外推只是对已经看见的威胁做短期估计。
#ifdef REFUGE_ROOM
// 每行分成两个字。跨字移位让第 127、128 格之间的缝和别处一致。
struct Bits {
    using Word = __uint128_t;
    Word lo, hi;
    constexpr Bits(Word a = 0, Word b = 0) : lo(a), hi(b) {}
    template<class T> explicit constexpr operator T() const { return T(lo); }
    explicit constexpr operator bool() const { return lo || hi; }
    constexpr Bits operator~() const { return {~lo, ~hi}; }
    constexpr Bits operator&(Bits b) const { return {lo & b.lo, hi & b.hi}; }
    constexpr Bits operator|(Bits b) const { return {lo | b.lo, hi | b.hi}; }
    Bits &operator&=(Bits b) { return *this = *this & b; }
    Bits &operator^=(Bits b) {
        lo ^= b.lo;
        hi ^= b.hi;
        return *this;
    }
    // 调用方已保证至少有一位为 1。
    int first() const {
        Word x = lo ? lo : hi;
        return (lo ? 0 : 128) + (uint64_t(x) ? __builtin_ctzll(uint64_t(x)) : 64 + __builtin_ctzll(uint64_t(x >> 64)));
    }
    void pop() {
        Word &x = lo ? lo : hi;
        x &= x - 1;
    }
    constexpr bool operator==(Bits b) const { return lo == b.lo && hi == b.hi; }
    constexpr Bits operator<<(int k) const {
        if (!k) return *this;
        if (k >= 128) return {0, lo << (k - 128)};
        return {lo << k, (hi << k) | (lo >> (128 - k))};
    }
    constexpr Bits operator>>(int k) const {
        if (!k) return *this;
        if (k >= 128) return {hi >> (k - 128), 0};
        return {(lo >> k) | (hi << (128 - k)), hi >> k};
    }
};
#endif

// 两种分辨率共用投影。按整格覆盖，中心不变，格宽只影响边界的取整。
template <int width, int rowsCount, int cell, typename Mask>
struct SafetyGrid {
    static constexpr int side = width, height = rowsCount, horizon = REFUGE_HORIZON;
    static constexpr int pitch = cell;
    using Bits = Mask;
    static constexpr int center = side / 2;
    static_assert(side <= int(8 * sizeof(Bits)), "安全区超出行掩码范围");
    using Rows = std::array<Bits, height>;
    Point origin;

    std::array<Rows, horizon> free{};
    // 外推的起点是观测帧。方向误差按弹道法向增长，包含已经排队的输入时间。
    // 对矩形判定取两侧极限方向的轴向包围，真实碰撞不使用这个范围。
    static Point forecastPadding(const Moving &m, int elapsed, double margin) {
        const double pad = margin + .5 * pitch;
        return {pad + elapsed * std::abs(m.uncertaintyX), pad + elapsed * std::abs(m.uncertaintyY)};
    }
    static Bits range(int left, int right) {
        left = std::max(0, left);
        right = std::min(side - 1, right);
        return left > right ? 0 : (~Bits(0) << left) & (~Bits(0) >> (sizeof(Bits) * 8 - 1 - right));
    }
    template <class Lasers>
    SafetyGrid(Point p, const std::unordered_map<int64_t, Moving> &motion, int level, double margin, int delay,
                const Lasers &lasers)
        : origin{p.x - center * pitch, p.y - height / 2 * pitch} {
        auto board = range(int(std::ceil((-184 - origin.x) / pitch)), int(std::floor((184 - origin.x) / pitch)));
        for (auto &rows : free)
            for (int y = 0; y < height; ++y)
                rows[y] = origin.y + pitch * y >= -208 && origin.y + pitch * y <= playerMotion.top ? board : 0;
        for (const auto &entry : motion) {
            const auto &m = entry.second;
            const auto &r = m.row.v;
            // 预警本身不造成碰撞，但已显示的完整光柱会影响随后可用的空间。
            auto hint = lasers.find(int(r[1]));
            bool phase = r[3] == 3 && hint != lasers.end();
            bool warning = r[3] == 3 && r[12] == 3 && (r[17] == 1 || r[17] == 2);
            bool forecast = r[11] == 1;
#ifdef REFUGE_ROOM
            // 已观测到运动信息的普通弹可能在下一次可控输入前生效。
            // 只凭当前观测做保守投影，不推断何时激活，也不改变实际碰撞开关。
            forecast |= r[12] == 0 && r[3] <= 2 && r[16] == 1;
#endif
            if (!phase && !warning && (!forecast || r[12] >= 3))
                continue;
            if (level == 29 && r[12] == 2 && r[9] == 6)
                continue;
            int type = int(r[3]);
            for (int j = 0; j < horizon; ++j) {
                int t = delay + j + 1;
                double cx = r[4] + t * m.vx - origin.x, cy = r[5] + t * m.vy - origin.y;
                const auto [ex, ey] = forecastPadding(m, t, margin);
                if (type <= 2 || type == 5) {
                    double radius = std::abs(r[6]) + std::abs(r[7]);
                    if (cx + radius + ex < 0 || cx - radius - ex > (side - 1) * pitch || cy + radius + ey < 0 ||
                        cy - radius - ey > (height - 1) * pitch)
                        continue;
                }
                // 轴对齐弹框一次扣除整段。重复覆盖同一个空隙不会叠加费用。
                if (type == 2 && r[8] == 0 && m.vr == 0) {
                    if (r[6] < 0 || r[7] < 0)
                        continue;
                    auto bits = range(int(std::ceil((cx - r[6] - ex) / pitch)), int(std::floor((cx + r[6] + ex) / pitch)));
                    int lo = std::max(0, int(std::ceil((cy - r[7] - ey) / pitch))),
                        hi = std::min(height - 1, int(std::floor((cy + r[7] + ey) / pitch)));
                    for (int y = lo; y <= hi; ++y)
                        free[j][y] &= ~bits;
                    continue;
                }
                if (type == 0 || type == 5) {
                    if (r[6] <= 0)
                        continue;
                    int lo = std::max(0, int(std::ceil((cy - r[6] - ey) / pitch))),
                        hi = std::min(height - 1, int(std::floor((cy + r[6] + ey) / pitch)));
                    for (int y = lo; y <= hi; ++y) {
                        double dy = std::max(0., std::abs(pitch * y - cy) - ey);
                        double dx = std::sqrt(std::max(0., sq(r[6]) - dy * dy)) + ex;
                        free[j][y] &= ~range(int(std::ceil((cx - dx) / pitch)), int(std::floor((cx + dx) / pitch)));
                    }
                    continue;
                }
                Row projected = extrapolateObserved(m, t);
                if (phase) {
                    const auto &h = hint->second;
                    double age = h.age + t;
                    if (age <= h.start || age > h.start + h.active)
                        continue;
                    projected.v[4] = h.x;
                    projected.v[5] = h.y;
                    projected.v[6] = projected.v[14] = 0;
                    projected.v[7] = h.length;
                    projected.v[8] = h.angle + m.vr * std::min(double(t), h.rotationLeft);
                    projected.v[15] = h.width / 2;
                } else if (warning && r[17] == 1 && t < r[16])
                    continue;
                Shape s(projected);
                int left = std::max(0, int(std::ceil((s.x0 - origin.x - ex) / pitch))),
                    right = std::min(side - 1, int(std::floor((s.x1 - origin.x + ex) / pitch)));
                int lo = std::max(0, int(std::ceil((s.y0 - origin.y - ey) / pitch))),
                    hi = std::min(height - 1, int(std::floor((s.y1 - origin.y + ey) / pitch)));
                if (type == 3 && projected.v[6] == 0 && projected.v[14] == 0) {
                    // 等宽光柱以两对边界求逐行覆盖，避免在整块包围盒逐点采样。
                    double padAxis = (margin + .5 * pitch) * (std::abs(s.si) + std::abs(s.co));
                    for (int y = lo; y <= hi; ++y) {
                        double dy = origin.y + pitch * y - projected.v[5], a = left, b = right;
                        auto clip = [&](double u, double v, double l, double h) {
                            if (std::abs(u) < 1e-10) {
                                if (v < l || v > h)
                                    a = b + 1;
                                return;
                            }
                            double x = (l - v) / (u * pitch), z = (h - v) / (u * pitch);
                            a = std::max(a, std::min(x, z));
                            b = std::min(b, std::max(x, z));
                        };
                        double dx = origin.x - projected.v[4];
                        clip(s.co, dx * s.co + dy * s.si, -padAxis, projected.v[7] + padAxis);
                        clip(-s.si, -dx * s.si + dy * s.co, -projected.v[15] - padAxis,
                             projected.v[15] + padAxis);
                        if (a <= b)
                            free[j][y] &= ~range(int(std::ceil(a)), int(std::floor(b)));
                    }
                    continue;
                }
                for (int y = lo; y <= hi; ++y)
                    for (int x = left; x <= right; ++x) {
                        double px = origin.x + pitch * x, py = origin.y + pitch * y;
                        bool hit = false;
                        for (int u = -1; u <= 1 && !hit; ++u)
                            for (int v = -1; v <= 1; ++v)
                                if (s.hit(px + ex * u, py + ey * v)) {
                                    hit = true;
                                    break;
                                }
                        if (hit)
                            free[j][y] &= ~(Bits(1) << x);
                    }
            }
        }
    }
    static Rows erode(const Rows &r, int n) {
        Rows out{};
        for (int y = n; y < height - n; ++y) {
            auto row = r[y] & r[y - n] & r[y + n];
            out[y] = row & (row << n) & (row >> n);
        }
        return out;
    }
};

#ifdef REFUGE_ROOM
using LocalSafety = SafetyGrid<144, 64, 1, Bits>;
using FieldSafety = SafetyGrid<96, 112, 4, __uint128_t>;
#else
using LocalSafety = SafetyGrid<64, 64, 1, uint64_t>;
#endif

// 区域分数由离边界的余量及可以延续到的下一帧安全区决定。只回推分数，不建路线树。
struct LocalPlanner {
    struct Input {
        int x = 0, y = 0;
        bool focus = true;
    };
    static constexpr int delay = 12, side = LocalSafety::side, height = LocalSafety::height;
    static constexpr int stride = side + 16, offset = 8 * stride + 8;
    static constexpr int horizon = LocalSafety::horizon, refresh = REFUGE_REFRESH;
    static_assert(refresh >= 1 && refresh <= horizon && horizon <= 120, "安全区刷新间隔或时长越界");
    std::deque<Input> pending;
    int noClearPlan = 0, updates = 0;
    static Point advance(Point p, Input a) { return playerMotion.step(p, a.x, a.y, a.focus); }
    using Grid = std::array<int16_t, stride * (height + 16)>;
    std::vector<Grid> values;
    static constexpr int wall = 28000;
    static int index(int x, int y) { return offset + y * stride + x; }
#ifdef REFUGE_ROOM
    // 录像里低速微调是常态。低速与停留同价，只有高速移动另外收费。
    static constexpr int slowAxis = 0, slowDiagonal = 0, fastAxis = 7, fastDiagonal = 7;
#else
    static constexpr int slowAxis = 7, slowDiagonal = 9, fastAxis = 16, fastDiagonal = 18;
#endif
    static constexpr int toll(Input key) {
        if (!key.x && !key.y)
            return 0;
        const bool diagonal = key.x && key.y;
        return key.focus ? (diagonal ? slowDiagonal : slowAxis) : (diagonal ? fastDiagonal : fastAxis);
    }
#ifdef REFUGE_ROOM
    // 对同一安全区内的可站像素，按录像回到下方后的站位给出平滑偏好。
    // 横向居中，纵向在下边界上方约 26 像素。按世界坐标计算，局部窗口移动时不重置。
    static constexpr double preferredY = -208. + 26.;
    static constexpr double positionScale = 25.;
    static int positionCost(double offset) {
        const double u = offset / positionScale;
        return int(std::round(2. * (u * u)));
    }
    // 在含方向误差的安全区内，逐格测量到边界还可容纳多少圈。
    // 以 10 格为软目标，狭窄区域仍可走。它和决定能否通行的硬余量相互独立。
    static constexpr int timing = 3, timingCap = 600;
    static constexpr int clearance = 10;
    static constexpr int edgeScale = 50;
    static constexpr int edgeCost(int depth) {
        // 缺口除以可用宽度后取平方。越贴边代价增长越快，宽区统一保留 1 分底价。
        const int missing = std::max(0, clearance - depth);
        const int width2 = (depth + 1) * (depth + 1);
        return std::max(1, (edgeScale * missing * missing + width2 / 2) / width2);
    }
    struct ClearanceRows {
        std::array<LocalSafety::Rows, clearance - 1> layers;
        explicit ClearanceRows(const LocalSafety::Rows &mask) {
            layers[0] = LocalSafety::erode(mask, 1);
            for (size_t i = 1; i < layers.size(); ++i)
                layers[i] = LocalSafety::erode(layers[i - 1], 1);
        }
        // 一次查表展开 8 个相邻像素，每字节最多累加 9 圈。
        using Depth = std::array<uint8_t, side>;
        Depth rowDepth(int y) const {
            static constexpr auto bytes = []() constexpr {
                std::array<uint64_t, 256> table{};
                for (int i = 0; i < 256; ++i)
                    for (int j = 0; j < 8; ++j)
                        table[i] |= uint64_t((i >> j) & 1) << (8 * j);
                return table;
            }();
            Depth depth;
            for (int x = 0; x < side; x += 8) {
                uint64_t count = 0;
                for (const auto &row : layers)
                    count += bytes[uint8_t(row[y] >> x)];
#if defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__
                count = __builtin_bswap64(count);
#endif
                std::memcpy(&depth[x], &count, 8);
            }
            return depth;
        }
        int cost(int x, int y) const { return edgeCost(rowDepth(y)[x]); }
    };
    // 13×13 的观察邻域。16 个分值单位等于一个完全安全的像素。
    // 使用两种轴序取均值，因此满面积的分母包含因子 2。
    static constexpr int radius = 6, span = radius * 2 + 1, pixel = 16;
    static constexpr int full = span * span * pixel * 2, gate = 6 * pixel;
    static constexpr int halfScoreCost = 96;
    static constexpr int fractionBits = 7, one = 1 << fractionBits;
    using Plane = std::array<uint16_t, stride * (height + 16)>;
    static_assert(radius <= 8 && span * pixel * one < 65536, "安全区邻域超过缓冲或积分范围");
    struct Edges {
        Plane lo, hi;
    };
    // 同时处理相邻的独立起点。向量路径和标量路径使用相同的整数舍入。
#if defined(__AVX2__) && (defined(__GNUC__) || defined(__clang__)) && !defined(REFUGE_SCALAR)
    typedef uint16_t Lane __attribute__((vector_size(32), aligned(1), may_alias));
    static constexpr Lane laneBits = {1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32768};
#else
    using Lane = uint16_t;
    static constexpr Lane laneBits = 1;
#endif
    static constexpr int lanes = sizeof(Lane) / sizeof(uint16_t);
    static_assert(side % lanes == 0, "向量长度必须整除评分窗口宽度");
    static Lane load(const Plane &src, int i) { return *reinterpret_cast<const Lane *>(src.data() + i); }
    static void store(Plane &dst, int i, Lane a) { *reinterpret_cast<Lane *>(dst.data() + i) = a; }
    static Lane nonzero(Lane x) {
        // 分数和系数都不超过 128。非零值经无符号取负后，最高位为 1。
        Lane negative = Lane{} - x;
        return Lane{} - (negative >> 15);
    }
    static Lane scale(Lane x, Lane factor) {
        // 最大乘积为 13 × 16 × 128，16 位足够。
        return (x * factor + uint16_t(one / 2)) >> fractionBits;
    }
    // 只从逐像素的安全分计算截面。每个满分像素折合一格，遇不可站格终止。
    template <int axis> static void widths(const Plane &q, Plane &w) {
        for (int y = 0; y < height; ++y)
            for (int x = 0; x < side; x += lanes) {
                int i = index(x, y);
                Lane sum = load(q, i), lo = nonzero(sum), hi = lo;
                for (int k = 1; k <= radius; ++k) {
                    Lane a = load(q, i - k * axis), b = load(q, i + k * axis);
                    lo &= nonzero(a);
                    hi &= nonzero(b);
                    sum += (a & lo) + (b & hi);
                }
                store(w, i, sum);
            }
    }
    // 横穿用纵截面，竖穿用横截面。连续的窄格合为一条缝，按其平均
    // 有效宽度计算系数。只在走出窄段、进入宽区的那条有向边上扣一次。
    template <int axis> static void exits(const Plane &q, Edges &edge) {
        Plane w;
        widths<(axis == 1 ? stride : 1)>(q, w);
        constexpr int length = axis == 1 ? side : height;
        for (int line = 0; line < (axis == 1 ? height : side); ++line) {
            const int origin = axis == 1 ? index(0, line) : index(line, 0);
            int i = origin;
            int start = i, total = 0, count = 0;
            for (int k = 0; k <= length; ++k, i += axis) {
                int width = k == length ? 0 : w[i];
                if (k < length)
                    edge.lo[i] = edge.hi[i] = width ? one : 0;
                if (width > 0 && width < gate) {
                    if (!count)
                        start = i;
                    ++count;
                    total += width;
                } else if (count) {
                    int factor = (one * total + gate * count / 2) / (gate * count);
                    if (width)
                        edge.hi[i] = uint16_t(factor);
                    if (start > origin && w[start - axis])
                        edge.lo[start - axis] = uint16_t(factor);
                    total = count = 0;
                }
            }
        }
    }
    // 逐格向两侧取值，系数只影响出口以后的像素。穿过多条缝时相乘。
    template <int axis, bool add> static void spread(const Plane &input, const Edges &edge, Plane &output) {
        for (int y = 0; y < height; ++y)
            for (int x = 0; x < side; x += lanes) {
                int i = index(x, y);
                Lane lo = Lane{} + uint16_t(one), hi = lo, s = load(input, i);
                for (int k = 1; k <= radius; ++k) {
                    int a = i - k * axis, b = i + k * axis;
                    lo = scale(lo, load(edge.lo, a));
                    hi = scale(hi, load(edge.hi, b));
                    s += scale(lo, load(input, a)) + scale(hi, load(input, b));
                }
                if (add)
                    s += load(output, i);
                store(output, i, s & nonzero(load(edge.hi, i)));
            }
    }
    static std::array<int, full + 1> makeCurve() {
        std::array<int, full + 1> fees;
        for (int i = 0; i <= full; ++i) {
            double a = double(i) / full;
            fees[i] = int(std::round(6 * (1 - a)));
        }
        return fees;
    }
    struct PixelRoom {
        Plane q{}, tmp{}, mass{};
        Edges x{}, y{};
        // 只读本帧已有的像素代价。它已经包含可到达的未来代价，
        // 近处即将关闭的通路也会缩窄。正分表示可站，墙恒为零。
        static uint16_t quality(int z) {
            if (z >= wall)
                return 0;
            int denominator = halfScoreCost + z;
            return uint16_t(std::max(1, (pixel * halfScoreCost + denominator / 2) / denominator));
        }
        void update(Grid &v, const std::array<int, full + 1> &fees) {
            for (int j = 0; j < height; ++j)
                for (int k = 0; k < side; ++k) {
                    int i = index(k, j), z = v[i];
                    q[i] = quality(z);
                }
            exits<1>(q, x);
            exits<stride>(q, y);
            // 横后纵和纵后横各积一次。两条路径都被墙隔断时贡献为零。
            spread<1, false>(q, x, tmp);
            spread<stride, false>(tmp, y, mass);
            spread<stride, false>(q, y, tmp);
            spread<1, true>(tmp, x, mass);
            for (int j = 0; j < height; ++j)
                for (int k = 0; k < side; ++k) {
                    int i = index(k, j);
                    if (v[i] < wall)
                        v[i] = int16_t(std::min(27500, v[i] + fees[mass[i]]));
                }
        }
    };
    // 只跟踪截面完整的小缝。两个端点都必须在安全区内，窗口边缘不能当作弹墙。
    static constexpr int tiny = gate / 2;
    struct Slot {
        int lo, hi, line, width;
    };
    struct Apertures {
        std::vector<Slot> rows, cols;
        void collect(const LocalSafety::Rows &mask, const Plane &q) {
            rows.clear();
            cols.clear();
            for (int y = 0; y < height; ++y) {
                auto row = mask[y];
                for (auto b = row & ~(row << 1) & ~LocalSafety::Bits(1); b; b.pop()) {
                    int x = b.first();
                    int n = (~(row >> x)).first();
                    if (n > span || x + n >= side)
                        continue;
                    int w = 0;
                    for (int k = 0; k < n; ++k)
                        w += q[index(x + k, y)];
                    rows.push_back({x, x + n - 1, y, w});
                }
                if (!y)
                    continue;
                for (auto b = row & ~mask[y - 1]; b; b.pop()) {
                    int x = b.first(), end = y + 1;
                    while (end < height && end - y <= span && q[index(x, end)])
                        ++end;
                    if (end - y > span || end >= height)
                        continue;
                    int w = 0;
                    for (int k = y; k < end; ++k)
                        w += q[index(x, k)];
                    cols.push_back({y, end - 1, x, w});
                }
            }
        }
        // 同轴截面须有重叠。允许弹排整体移动，优先匹配两端最接近的截面。
        // 同样可信时取较小的损失。无匹配、仅平移或分值单独起伏均不判收口。
        static int rate(const Slot &a, const std::vector<Slot> &after) {
            if (a.width >= tiny)
                return 0;
            int best = 100000, loss = 0;
            for (const Slot &b : after) {
                int d = std::abs(a.line - b.line);
                if (d > 4 * timing || a.lo > b.hi || a.hi < b.lo)
                    continue;
                int l = std::abs(a.lo - b.lo), h = std::abs(a.hi - b.hi);
                if (std::max(l, h) > 2 * timing)
                    continue;
                int diff = 3 * (l + h) + d;
                int shrink = b.hi - b.lo < a.hi - a.lo ? std::max(0, a.width - b.width) : 0;
                if (diff < best || (diff == best && shrink < loss)) {
                    best = diff;
                    loss = shrink;
                }
            }
            // 三帧内每帧的相对缩幅，临近小缝上限时平滑趋零。定点单位 1/256。
            return loss * (tiny - a.width) * 256 / (timing * a.width * tiny);
        }
        template <int axis>
        static void apply(Grid &v, const std::vector<Slot> &now, const std::vector<Slot> &after) {
            for (const Slot &a : now) {
                int fee = pixel * rate(a, after);
                if (!fee)
                    continue;
                // 只影响这个截面的可站格。保持原本的墙、缝后面积和穿过次数不变。
                for (int j = a.lo; j <= a.hi; ++j) {
                    int i = axis == 1 ? index(j, a.line) : index(a.line, j);
                    v[i] = int16_t(std::min(27500, v[i] + fee));
                }
            }
        }
    };
    // 全屏每格 4 像素。外圈只估算整格余量及后续可走空间，窄缝在精细网格内判断。
    static constexpr int fieldStride = FieldSafety::side + 2;
    static constexpr int fieldSize = fieldStride * (FieldSafety::height + 2);
    using Field = std::array<int16_t, fieldSize>;
    std::vector<Field> field;
    std::vector<std::array<uint16_t, fieldSize>> depths;
    static int fieldIndex(double x, double y) {
        int i = int(std::floor((x + 194) / 4)), j = int(std::floor((y + 226) / 4));
        if (unsigned(i) >= FieldSafety::side || unsigned(j) >= FieldSafety::height)
            return 0;
        return (j + 1) * fieldStride + (i + 1);
    }
    static int farFuture(const int16_t *p) {
        int z = *p;
        // 粗格对角距离超过一帧的高速位移。近处仍逐帧比较全部按键。
        for (int j : {1, fieldStride})
            z = std::min(z, std::min(p[j], p[-j]) + fastAxis);
        return z * 63 / 64;
    }
    void scoreField(const FieldSafety &all) {
        if (field.empty()) {
            field.resize(horizon + 1);
            depths.resize(horizon);
            for (auto &grid : field)
                grid.fill(wall);
            for (int y = 0; y < FieldSafety::height; ++y)
                std::fill_n(field.back().data() + (y + 1) * fieldStride + 1, FieldSafety::side, 0);
        }
        std::array<uint16_t, FieldSafety::side> lateral;
        for (int x = 0; x < FieldSafety::side; ++x)
            lateral[x] = positionCost(all.origin.x + x * 4);
        for (int t = horizon - 1; t >= 0; --t) {
            const auto &mask = all.free[t];
            auto steady = mask;
            for (int j = std::max(0, t - timing); j <= std::min(t + timing, horizon - 1); ++j)
                for (int y = 0; y < FieldSafety::height; ++y)
                    steady[y] &= all.free[j][y];
            auto m1 = FieldSafety::erode(mask, 1), m2 = FieldSafety::erode(m1, 1);
            auto s1 = FieldSafety::erode(steady, 1), s2 = FieldSafety::erode(s1, 1);
            for (int y = 0; y < FieldSafety::height; ++y) {
                int vertical = positionCost(all.origin.y + y * 4 - preferredY);
                int line = (y + 1) * fieldStride + 1;
                for (int x = 0; x < FieldSafety::side; x += lanes) {
                    int i = line + x;
                    auto maskAt = [x, y](const FieldSafety::Rows &slice) {
                        Lane bits = Lane{} + uint16_t(slice[y] >> x);
                        return nonzero(bits & laneBits);
                    };
                    Lane ok = maskAt(mask), a = maskAt(m1), b = maskAt(m2);
                    Lane c = maskAt(s1), d = maskAt(s2);
                    Lane clearance = (ok & uint16_t(2)) + (a & uint16_t(4)) + (b & uint16_t(4));
                    clearance += (maskAt(steady) & uint16_t(32)) + (c & uint16_t(64)) + (d & uint16_t(64));
                    *reinterpret_cast<Lane *>(depths[t].data() + i) = clearance;
                    // 以整格中最靠近障碍的一侧计算。两圈以外统一按 8 像素的下界计。
                    constexpr uint16_t tight = edgeCost(0), open = edgeCost(4), easy = edgeCost(8);
                    Lane fee = Lane{} + uint16_t(vertical + tight + timingCap);
                    fee += *reinterpret_cast<const Lane *>(lateral.data() + x);
                    fee -= (a & uint16_t(tight - open)) + (b & uint16_t(open - easy));
                    fee -= (c & uint16_t(timingCap - open)) + (d & uint16_t(open - easy));
                    const auto *p = field[t + 1].data() + i;
                    auto take = [p](int j) { return *reinterpret_cast<const Lane *>(p + j); };
                    Lane best = take(0);
                    for (int j : {1, fieldStride})
                        best = minCost(best, minCost(take(j), take(-j)) + uint16_t(fastAxis));
                    Lane total = minCost(best - ((best + uint16_t(63)) >> 6) + fee, Lane{} + uint16_t(27500));
                    *reinterpret_cast<Lane *>(field[t].data() + i) = (total & ok) | ((Lane{} + uint16_t(wall)) & ~ok);
                }
            }
        }
    }
    std::array<int, stride * (height + 16)> cellMap;
    void boundary(const LocalSafety &area) {
        for (int y = -fast; y < height + fast; ++y)
            for (int x = -fast; x < side + fast; ++x) {
                int i = index(x, y);
                cellMap[i] = fieldIndex(area.origin.x + x, area.origin.y + y);
                if (unsigned(x) < side && unsigned(y) < height)
                    continue;
                for (int t = 0; t <= horizon; ++t)
                    values[t][i] = field[t][cellMap[i]];
            }
    }
    // 裁剪线不是墙。仅在精细网格的距离被截断时，用全屏安全区补足可确认的圈数。
    void fillEdges(int t, int y, ClearanceRows::Depth &near, ClearanceRows::Depth &steady) const {
        int v = std::min(y, height - 1 - y);
        for (int x = 0; x < side; ++x) {
            if (v >= clearance && x == clearance)
                x = side - clearance;
            int c = std::min({x, side - 1 - x, v});
            int d = depths[t][cellMap[index(x, y)]];
            if (near[x] == c)
                near[x] = uint8_t(std::max(c, (d & 15) - 2));
            if (steady[x] == c)
                steady[x] = uint8_t(std::max(c, (d >> 4) - 2));
        }
    }
    // 延续输入不收费。统计的是连续按住同一方向和速度的时长，包括上次已排队的输入。
    static bool same(Input a, Input b) { return a.x == b.x && a.y == b.y && a.focus == b.focus; }
    static int turn(Input prev, Input key, int age) {
        if (same(prev, key))
            return 0;
        const bool pause = (!prev.x && !prev.y) || (!key.x && !key.y);
        const int dot = prev.x * key.x + prev.y * key.y;
        // 点积区分小幅转向、直角和折返。起停比折返便宜，按键时间过短会额外收费。
        int fee = pause ? 1 : dot < 0 ? 65 : dot == 0 ? 16 : 3;
        if (!pause && prev.focus != key.focus)
            fee += 12;
        const int shortfall = std::max(0, 4 - age);
        fee += shortfall * (pause ? 3 : 7);
        return (fee + 1) / 2 + (prev.focus != key.focus ? 15 : 0) +
               (prev.focus && key.focus ? 0 : 12);
    }
    // 在安全区分数中比较连续按键的总成本。每帧都能换向，没有锁定方向或强制按键时长。
    // 多看几帧，避免刚好把折返藏在下一次更新里。远期仍由完整预测的像素分提供。
    static constexpr int keep = 32, look = std::min(horizon, refresh + 6);
    struct Way {
        Point p;
        int spent = 0, age = 0;
        Input prev{};
        // 记住最近五次输入中每个轴最后一次非零的方向。斜向过渡或停一帧不抹去折返。
        int lastX = 0, lastY = 0, turns = 0;
        static int remember(int history, int direction) {
            return direction ? direction * 5 : history - (history > 0) + (history < 0);
        }
        void update(Input key) {
            lastX = remember(lastX, key.x);
            lastY = remember(lastY, key.y);
            turns = ((turns << 1) | !same(prev, key)) & 15;
            age = same(prev, key) ? age + 1 : 1;
            prev = key;
        }
        int change(Input key) const {
            if (same(prev, key))
                return 0;
            int back = std::max(0, -lastX * key.x) + std::max(0, -lastY * key.y);
            int recent = __builtin_popcount(turns);
            return 4 * back + 8 * recent * recent;
        }
        std::array<Input, refresh> keys{};
    };
    struct Option {
        int estimate, spent, from, cell;
        Input key;
        Point p;
    };
    void trace(Point p, const LocalSafety &area) {
        std::array<Way, keep> active{}, next{};
        active[0].p = p;
        for (auto key : pending)
            active[0].update(key);
        std::array<Option, 17 * keep> options;
        std::array<uint8_t, side * height + fieldSize> seen{};
        int n = 1;
        for (int t = 0; t < look; ++t) {
            int count = 0;
            for (int k = 0; k < n; ++k) {
                const Way &w = active[k];
                for (bool focus : {true, false})
                    for (int dy = -1; dy <= 1; ++dy)
                        for (int dx = -1; dx <= 1; ++dx) {
                            if (!dx && !dy && !focus)
                                continue;
                            Input key{dx, dy, focus};
                            Point q = advance(w.p, key);
                            int x = int(std::round(q.x - area.origin.x));
                            int y = int(std::round(q.y - area.origin.y));
                            int fee = w.spent + turn(w.prev, key, w.age) + toll(key) + w.change(key);
                            int z, tail, cell;
                            if (unsigned(x) < side && unsigned(y) < height) {
                                int i = index(x, y);
                                z = values[t][i];
                                if (z == wall)
                                    continue;
                                tail = futureCost(values[t + 1].data() + i);
                                cell = y * side + x;
                            } else {
                                if (field.empty())
                                    continue;
                                int j = fieldIndex(q.x, q.y);
                                z = field[t][j];
                                if (z == wall)
                                    continue;
                                tail = farFuture(field[t + 1].data() + j);
                                cell = side * height + j;
                            }
                            // 回推中包含的远期费用只用于排序。
                            int spent = fee + z - std::min(z, tail);
                            options[count++] = {fee + z, spent, k, cell, key, q};
                        }
            }
            if (!count) {
                if (t < refresh)
                    ++noClearPlan;
                break;
            }
            auto less = [](const Option &a, const Option &b) { return a.estimate < b.estimate; };
            const int take = std::min(count, keep * 3);
            if (take < count)
                std::nth_element(options.begin(), options.begin() + take, options.begin() + count, less);
            std::sort(options.begin(), options.begin() + take, less);
            // 同一落点保留花费最低的输入历史，留出名额给别的出口。
            n = 0;
            for (int k = 0; k < take && n < keep; ++k) {
                const Option &o = options[k];
                if (seen[o.cell] == t + 1)
                    continue;
                seen[o.cell] = uint8_t(t + 1);
                Way &w = next[n++];
                w = active[o.from];
                w.p = o.p;
                w.spent = o.spent;
                w.update(o.key);
                if (t < refresh)
                    w.keys[t] = o.key;
            }
            std::copy_n(next.begin(), n, active.begin());
        }
        for (auto key : active[0].keys)
            pending.push_back(key);
    }
#endif
    int slow = 0, fast = 0, sd = 0, fd = 0;
#ifdef REFUGE_ROOM
    // 像素分回推和逐步结算使用同一组移动费用。每条向量一次处理 16 个落点。
    static Lane minCost(Lane a, Lane b) { return a < b ? a : b; }
    Lane futureRow(const int16_t *p) const {
        auto take = [p](int d) { return *reinterpret_cast<const Lane *>(p + d); };
        auto pair = [&](int d) { return minCost(take(-d), take(d)); };
        auto axis = [&](int d) { return minCost(pair(d), pair(stride * d)); };
        auto diag = [&](int d) { return minCost(pair((stride + 1) * d), pair((stride - 1) * d)); };
        Lane cost = minCost(take(0), axis(slow) + uint16_t(slowAxis));
        cost = minCost(cost, axis(fast) + uint16_t(fastAxis));
        cost = minCost(cost, diag(sd) + uint16_t(slowDiagonal));
        cost = minCost(cost, diag(fd) + uint16_t(fastDiagonal));
        // floor(63 × c / 64) 等于 c − ceil(c / 64)，中间值不超过 16 位。
        return cost - ((cost + uint16_t(63)) >> 6);
    }
#endif
    int futureCost(const int16_t *p) const {
        auto axis = [&](int d) {
            return std::min(std::min(p[-d], p[d]), std::min(p[-stride * d], p[stride * d]));
        };
        auto diag = [&](int d) {
            return std::min(std::min(p[-stride * d - d], p[-stride * d + d]),
                            std::min(p[stride * d - d], p[stride * d + d]));
        };
        int future = std::min({int(*p), axis(slow) + slowAxis, axis(fast) + fastAxis,
                               diag(sd) + slowDiagonal, diag(fd) + fastDiagonal});
        return (future * 63) / 64;
    }
    void score(const LocalSafety &area) {
        if (values.empty()) {
            values.resize(horizon + 1);
            for (auto &v : values)
                v.fill(wall);
            for (int y = 0; y < height; ++y)
                std::fill_n(values.back().data() + index(0, y), side, 0);
        }
        // 仅在安全区内部传播。边缘可通行但较难修正，越过硬判定不能用较大远期收益抵偿。
        // 回推时在整数网格估算整帧的移动距离，真正发出的按键仍按原作精度执行。
        slow = int(std::round(playerMotion.slow * playerMotion.rate));
        fast = int(std::round(playerMotion.fast * playerMotion.rate));
        sd = int(std::round(playerMotion.slow * playerMotion.rate * std::sqrt(.5)));
        fd = int(std::round(playerMotion.fast * playerMotion.rate * std::sqrt(.5)));
        if (fast > 8 || fast < 0 || slow > 8 || slow < 0)
            throw std::runtime_error("自机移速超出安全区边界缓冲");
#ifdef REFUGE_ROOM
        static const auto fees = makeCurve();
        PixelRoom room;
        std::array<Apertures, timing + 1> openings;
        if (!field.empty())
            boundary(area);
        // 同一个窗口的 48 个切片共用这两组数，直接计入像素分。
        std::array<int, side> lateral{};
        std::array<int, height> vertical{};
        for (int i = 0; i < side; ++i)
            lateral[i] = positionCost(area.origin.x + i);
        for (int i = 0; i < height; ++i)
            vertical[i] = positionCost(area.origin.y + i - preferredY);
#endif
        for (int t = horizon - 1; t >= 0; --t) {
            const auto &mask = area.free[t];
#ifdef REFUGE_ROOM
            const ClearanceRows clearanceRows(mask);
            // 允许穿越时机有少量偏差，分数偏好前后几帧都能容身的缝。
            // 交集只影响软费用。当前能否站立仍按这一帧原有的掩码决定。
            auto steady = mask;
            for (int j = std::max(0, t - timing); j <= std::min(t + timing, horizon - 1); ++j)
                for (int y = 0; y < height; ++y)
                    steady[y] &= area.free[j][y];
            const ClearanceRows stableRows(steady);
#else
            auto a = LocalSafety::erode(mask, 1);
            auto b = LocalSafety::erode(a, 2);
            auto c = LocalSafety::erode(b, 3);
#endif
            for (int y = 0; y < height; ++y) {
#ifdef REFUGE_ROOM
                static constexpr auto depthFee = []() constexpr {
                    std::array<int, clearance> a{};
                    for (int i = 0; i < clearance; ++i)
                        a[i] = edgeCost(i);
                    return a;
                }();
                auto depthAt = clearanceRows.rowDepth(y);
                auto safeAt = stableRows.rowDepth(y);
                if (!field.empty())
                    fillEdges(t, y, depthAt, safeAt);
#endif
                auto *row = values[t].data() + index(0, y);
                const auto *next = values[t + 1].data() + index(0, y);
#ifdef REFUGE_ROOM
                std::array<uint16_t, side> feesAt;
                for (int x = 0; x < side; ++x)
                    feesAt[x] = uint16_t(depthFee[depthAt[x]] + std::min(timingCap, depthFee[safeAt[x]]) +
                                         lateral[x] + vertical[y]);
                for (int x = 0; x < side; x += lanes) {
                    Lane fee = *reinterpret_cast<const Lane *>(feesAt.data() + x);
                    Lane total = minCost(futureRow(next + x) + fee, Lane{} + uint16_t(27500));
                    Lane bits = Lane{} + uint16_t(mask[y] >> x);
                    Lane ok = nonzero(bits & laneBits);
                    *reinterpret_cast<Lane *>(row + x) = (total & ok) | ((Lane{} + uint16_t(wall)) & ~ok);
                }
#else
                for (int x = 0; x < side; ++x) {
                    auto p = next + x;
                    auto bit = LocalSafety::Bits(1) << x;
                    // 逐次腐蚀得到距边界至少1、3、6像素的区域。费用与按键代价使用同一整数尺度。
                    int cost = (c[y] & bit) ? 0 : (b[y] & bit) ? 1 : (a[y] & bit) ? 5 : 20;
                    row[x] = (mask[y] & bit) ? int16_t(std::min(27500, cost + futureCost(p))) : wall;
                }
#endif
            }
#ifdef REFUGE_ROOM
            room.update(values[t], fees);
            // 当前截面宽度始终取本次面积计算用的同一份 q，不从附加费反算。
            auto &here = openings[t % openings.size()];
            here.collect(mask, room.q);
            if (t + timing < horizon) {
                const auto &after = openings[(t + timing) % openings.size()];
                Apertures::apply<1>(values[t], here.rows, after.rows);
                Apertures::apply<stride>(values[t], here.cols, after.cols);
            }
#endif
        }
    }
    void choose(const LocalSafety &area, Point p) {
        score(area);
        ++updates;
#ifdef REFUGE_ROOM
        trace(p, area);
#else
        for (int t = 0; t < refresh; ++t) {
            int best = wall;
            Input selected{};
            for (bool focus : {true, false})
                for (int dy = -1; dy <= 1; ++dy)
                    for (int dx = -1; dx <= 1; ++dx) {
                        Input key{dx, dy, focus};
                        Point q = advance(p, key);
                        int x = int(std::round(q.x - area.origin.x)), y = int(std::round(q.y - area.origin.y));
                        if (x < 0 || x >= side || y < 0 || y >= height)
                            continue;
                        int value = values[t][index(x, y)] + toll(key);
                        if (value < best) {
                            best = value;
                            selected = key;
                        }
                    }
            if (best == wall)
                ++noClearPlan;
            pending.push_back(selected);
            p = advance(p, selected);
        }
#endif
    }
    template <class Lasers>
    Point step(Point p, const std::unordered_map<int64_t, Moving> &motion, int level, double margin,
               const Lasers &lasers) {
        // 前12帧是已经决定的实际输入，保留按键而非坐标，位置反馈与板边钳位仍逐帧生效。
        if (pending.empty())
            pending.resize(delay);
        if (pending.size() == delay) {
            Point start = p;
            for (auto key : pending)
                start = advance(start, key);
            LocalSafety area(start, motion, level, margin, delay, lasers);
#ifdef REFUGE_ROOM
            FieldSafety all({0, 0}, motion, level, margin, delay, lasers);
            scoreField(all);
#endif
            choose(area, start);
        }
        auto now = pending.front();
        pending.pop_front();
        return advance(p, now);
    }
};

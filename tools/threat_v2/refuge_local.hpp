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
template <int width, int rowsCount, int cell, typename Mask, int spacing = 1, int steps = REFUGE_HORIZON,
          int skip = 0>
struct SafetyGrid {
    static constexpr int side = width, height = rowsCount, horizon = steps;
    static constexpr int pitch = cell;
    using Bits = Mask;
    static constexpr int center = side / 2;
    static_assert(side <= int(8 * sizeof(Bits)), "安全区超出行掩码范围");
    using Rows = std::array<Bits, height>;
    Point origin;

    std::array<Rows, horizon> free{};
#ifdef REFUGE_ROOM
    // 同一安全区的两个属性。近处额外量出原地停留的余量，远处保留方向误差过大的投影。
    static constexpr int holdMargin = 4, distantCost = 3;
    static constexpr double spreadLimit = 3., spreadPerRefresh = 1.;
    std::array<Rows, pitch == 1 ? horizon : 0> room{};
    std::array<Rows, horizon> reliable{};
    // 仅有定时创建预告的局部窗口才需要光路掩码。它只参与停留费用。
    std::vector<Rows> lineClear;
    Rows board{};
    // 先在整个窗口量弹框余量，包括刚越过板边的子弹。只有选择落点时才裁掉屏外像素。
    Rows standable(int t) const {
        Rows rows = free[t];
        for (int y = 0; y < height; ++y)
            rows[y] &= board[y];
        return rows;
    }
    static bool uncertain(const Moving &m, int j, int delay) {
        if (j < REFUGE_REFRESH)
            return false;
        // 本轮输入之后，如果每次更新方向误差就会多出一个精细格，
        // 即使总误差还没到三格，也只给这条外推加风险分。两个分辨率共用游戏像素。
        const double t = delay + j + 1;
        const double spread2 = sq(m.uncertaintyX) + sq(m.uncertaintyY);
        return sq(REFUGE_REFRESH) * spread2 > sq(spreadPerRefresh) || sq(t) * spread2 > sq(spreadLimit);
    }
#endif
    // 外推的起点是观测帧。方向误差按弹道法向增长，包含已经排队的输入时间。
    // 对矩形判定取两侧极限方向的轴向包围，真实碰撞不使用这个范围。
    static Point forecastPadding(const Moving &m, int elapsed, double margin) {
        const double pad = margin + .5 * pitch;
        Point extra{};
#ifdef REFUGE_ROOM
        if (m.arc.restartAt && elapsed >= m.arc.restartAt) {
            Point spread = directionPerceptionSpread(m.arc.restartVelocity);
            const int tail = elapsed - m.arc.restartAt + 1;
            extra = {tail*std::abs(spread.x),tail*std::abs(spread.y)};
            elapsed -= tail;
        }
#endif
        // 沿两个轴分别保留实测位移的波动。额外误差最多 6 像素，匀速时为零。
        return {pad + extra.x + elapsed * std::abs(m.uncertaintyX) + std::min(6., elapsed * m.jitter.x),
                pad + extra.y + elapsed * std::abs(m.uncertaintyY) + std::min(6., elapsed * m.jitter.y)};
    }
    static Bits range(int left, int right) {
        left = std::max(0, left);
        right = std::min(side - 1, right);
        return left > right ? 0 : (~Bits(0) << left) & (~Bits(0) >> (sizeof(Bits) * 8 - 1 - right));
    }
    // 线段、实体、矩形光束和大椭圆的外接框有时覆盖全屏。这些判定均为凸集，
    // 每条水平扫描线至多命中一个连续区间。先解外框，再用原判定收紧两端。
    static void projectConvex(Rows &rows, const Shape &s, Point origin, double ex, double ey, int left, int right,
                              int lo, int hi) {
        const double *r = s.row.v;
        const double dx = r[6] - r[4], dy = r[7] - r[5];
        const double radius = std::abs(r[14]), extent = std::hypot(dx, dy) * radius;
        const double cx = r[6] + std::floor(r[14] / 2), cy = r[7] + std::floor(r[15] / 2);
        const double ix = std::trunc((r[6] - cx) * r[16] + cx), iy = std::trunc((r[7] - cy) * r[16] + cy);
        const double w = std::trunc(r[14] * r[16]), h = std::trunc(r[15] * r[16]);
        if (left > right || (s.type == 9 && (w <= 0 || h <= 0 || r[17] <= 0)))
            return;
        // 先裁掉整个实体都够不到的行。只使用外包络，不改变右、下开区间。
        if (s.type == 9) {
            double mid = r[5] - ((ix + w * .5) * s.si + (iy + h * .5) * s.co) * r[17];
            double d = (w * std::abs(s.si) + h * std::abs(s.co)) * .5 * r[17] + ey + 1e-6;
            lo = std::max(lo, int(std::ceil((mid - d - origin.y) / pitch)));
            hi = std::min(hi, int(std::floor((mid + d - origin.y) / pitch)));
        }
        for (int y = lo; y <= hi; ++y) {
            if (!rows[y])
                continue;
            for (int v = -1; v <= 1; ++v) {
                double py = origin.y + pitch * y + v * ey;
                if (py < s.y0 || py > s.y1)
                    continue;
                double a = s.x0, b = s.x1, off = py - r[5];
                auto clip = [&](double u, double c, double low, double high) {
                    // 这里是保守剔除；接近平行的边交给 hit 的原始浮点比较。
                    if (std::abs(u) < 1e-10)
                        return;
                    double x = r[4] + (low - c) / u, z = r[4] + (high - c) / u;
                    a = std::max(a, std::min(x, z) - 1e-6);
                    b = std::min(b, std::max(x, z) + 1e-6);
                };
                if (s.type == 9) {
                    clip(s.co, -off * s.si, ix * r[17], (ix + w) * r[17]);
                    clip(-s.si, -off * s.co, iy * r[17], (iy + h) * r[17]);
                } else if (s.type == 11) {
                    clip(s.co, off * s.si, -std::abs(r[6]), std::abs(r[6]));
                    clip(-s.si, off * s.co, -std::abs(r[7]), std::abs(r[7]));
                } else if (s.type == 4) {
                    clip(dy, -off * dx, -extent, extent);
                }
                // 椭圆和矩形可能用单精度判定，沿包围盒两端按实际形状收紧。
                if (a > b)
                    continue;
                for (int u = -1; u <= 1; ++u) {
                    int begin = std::max(left, int(std::ceil((a - origin.x - u * ex) / pitch - 1e-7)));
                    int end = std::min(right, int(std::floor((b - origin.x - u * ex) / pitch + 1e-7)));
                    if (!(rows[y] & range(begin, end)))
                        continue;
                    while (begin <= end && !s.hit(origin.x + pitch * begin + ex * u, py))
                        ++begin;
                    while (begin <= end && !s.hit(origin.x + pitch * end + ex * u, py))
                        --end;
                    rows[y] &= ~range(begin,end);
                }
            }
        }
    }
    template <class Lasers>
    SafetyGrid(Point p, const std::unordered_map<int64_t, Moving> &motion, int level, double margin, int delay,
                const Lasers &lasers, const Point *suffix = nullptr, int count = horizon)
        : origin{p.x - center * pitch, p.y - height / 2 * pitch} {
        auto limits = range(int(std::ceil((-184 - origin.x) / pitch)), int(std::floor((184 - origin.x) / pitch)));
#ifdef REFUGE_ROOM
        for (int y = 0; y < height; ++y)
            board[y] = origin.y + pitch * y >= -208 && origin.y + pitch * y <= playerMotion.top ? limits : 0;
        for (auto &rows : free)
            rows.fill(range(0, side - 1));
        reliable = free;
        if constexpr (pitch == 1)
            room = free;
#else
        for (auto &rows : free)
            for (int y = 0; y < height; ++y)
                rows[y] = origin.y + pitch * y >= -208 && origin.y + pitch * y <= playerMotion.top ? limits : 0;
#endif
        for (const auto &entry : motion) {
            const auto &m = entry.second;
            const auto &r = m.row.v;
            // 预警本身不造成碰撞，但已显示的完整光柱会影响随后可用的空间。
            auto hint = lasers.find(int(r[1]));
            bool phase = r[3] == 3 && hint != lasers.end();
            bool warning = r[12] == 3 && (r[17] == 1 || r[17] == 2 || r[17] == 4);
            bool timedObject = r[12] == 3 && (r[17] == 3 || (r[3] == 11 && r[17] == 5));
            bool forecast = r[11] == 1 || m.resumeAt;
#ifdef REFUGE_ROOM
            // 已观测到运动信息的普通弹可能在下一次可控输入前生效。
            // 只凭当前观测做保守投影，不推断何时激活，也不改变实际碰撞开关。
            forecast |= r[12] == 0 && r[3] <= 2 && r[16] == 1;
            forecast |= r[3]==3 && m.growth>0;
#endif
            if (r[3] == 10 || r[3] == 15 || (!phase && !warning && !timedObject && (!forecast || r[12] >= 3)))
                continue;
            if (level == 29 && r[12] == 2 && r[9] == 6)
                continue;
            int type = int(r[3]);
            bool aligned = type == 2 && r[8] == 0 && m.vr == 0;
#ifdef REFUGE_ROOM
            aligned &= m.flowTurn == 0;
            if constexpr (pitch == 1 && side > 1) {
                // 直线投影连同最大模糊包络都在窗口同一侧时，跳过整条弹道。
                // 这里只裁剪精细窗口，全屏安全区仍会计算这些弹。
                if (!m.resumeAt && !m.arc.speed && !m.learned.samples && !m.flow.x && !m.flow.y && type == 2 && r[8] == 0 && m.vr == 0) {
                    const int end = delay + skip + horizon * spacing;
                    auto pad = forecastPadding(m, end, margin + holdMargin);
                    auto outside = [end](double p, double speed, double extent, int limit) {
                        double q = p + speed * end;
                        return std::max(p, q) + extent < -1 || std::min(p, q) - extent > limit;
                    };
                    if (outside(r[4] - origin.x, m.vx, r[6] + pad.x, side) ||
                        outside(r[5] - origin.y, m.vy, r[7] + pad.y, height))
                        continue;
                }
            }
#endif
            for (int j = 0; j < count; ++j) {
                // 局部更新只投影剩余计划覆盖的格，几何、预警和余量与整张安全区共用。
                if constexpr (side == 1) {
                    if (suffix)
                        origin = suffix[j];
                }
                int t = delay + skip + (j + 1) * spacing;
                if constexpr (side == 1)
                    if (!free[j][0]) continue;
                if (m.expired(t)) break;
                if (m.paused(t)) continue;
                if ((timedObject || (warning && r[17] != 2)) && t < r[16])
                    continue;
                Point delta = m.linearDelta(t);
                double beamLength = r[7];
#ifdef REFUGE_ROOM
                if (m.arc.speed && (!m.resumeAt || t<m.pauseAt)) delta = m.arc.displacement(m.vx, m.vy, t);
                bool learned = !phase && m.learned.project(t, delta, beamLength);
                if (m.flow.x || m.flow.y)
                    delta = {t*m.flow.x,t*m.flow.y};
                double growth = m.growth*std::min(t,24);
#endif
                double cx = r[4] + delta.x - origin.x, cy = r[5] + delta.y - origin.y;
                auto project = [&](Rows &rows, double ex, double ey, double pad) {
                    if (type <= 2 || type == 5 || type == 6) {
                        double radius = std::abs(r[6]) + std::abs(r[7]);
                        if (type == 6)
                            radius += std::max(std::abs(r[4]-r[18]),std::abs(r[5]-r[19]));
#ifdef REFUGE_ROOM
                        if (!type) radius += growth;
#endif
                        if (cx + radius + ex < 0 || cx - radius - ex > (side - 1) * pitch || cy + radius + ey < 0 ||
                            cy - radius - ey > (height - 1) * pitch)
                            return;
                    }
                    // 轴对齐弹框一次扣除整段。重复覆盖同一个空隙不会叠加费用。
                    if (aligned) {
                        if (r[6] < 0 || r[7] < 0)
                            return;
                        auto bits = range(int(std::ceil((cx - r[6] - ex) / pitch)), int(std::floor((cx + r[6] + ex) / pitch)));
                        int lo = std::max(0, int(std::ceil((cy - r[7] - ey) / pitch))),
                            hi = std::min(height - 1, int(std::floor((cy + r[7] + ey) / pitch)));
                        for (int y = lo; y <= hi; ++y)
                            rows[y] &= ~bits;
                        return;
                    }
                    if (type == 0 || type == 5) {
                        if (r[6] <= 0)
                            return;
                        double radius = r[6];
#ifdef REFUGE_ROOM
                        if (!type) radius += growth;
#endif
                        int lo = std::max(0, int(std::ceil((cy - radius - ey) / pitch))),
                            hi = std::min(height - 1, int(std::floor((cy + radius + ey) / pitch)));
                        for (int y = lo; y <= hi; ++y) {
                            double dy = std::max(0., std::abs(pitch * y - cy) - ey);
                            double dx = std::sqrt(std::max(0., sq(radius) - dy * dy)) + ex;
                            rows[y] &= ~range(int(std::ceil((cx - dx) / pitch)), int(std::floor((cx + dx) / pitch)));
                        }
                        return;
                    }
                    Row projected = extrapolateObserved(m, t);
#ifdef REFUGE_ROOM
                    if (m.flow.x || m.flow.y) {
                        projected.v[4] = r[4] + delta.x;
                        projected.v[5] = r[5] + delta.y;
                        projected.v[8] = r[8] + t * m.flowTurn;
                        if (type == 6) {
                            projected.v[18] = r[18] + delta.x;
                            projected.v[19] = r[19] + delta.y;
                        }
                    }
                    if (learned) {
                        projected.v[4] = r[4] + delta.x;
                        projected.v[5] = r[5] + delta.y;
                        if (type == 3)
                            projected.v[7] = beamLength;
                    }
                    // 推挤外框接近板边时，即使没进致死内框，也可能被推出可动范围。
                    if (type == 9 && r[16] < 1)
                        projected.v[16] = 1;
#endif
                    if (phase) {
                        const auto &h = hint->second;
                        double age = h.age + t;
                        if (age <= h.start || age > h.start + h.active)
                            return;
                        projected.v[4] = h.x;
                        projected.v[5] = h.y;
                        projected.v[6] = projected.v[14] = 0;
                        projected.v[7] = h.length;
                        projected.v[8] = h.angle + m.vr * std::min(double(t), h.rotationLeft);
                        projected.v[15] = h.width / 2;
                    }
                    Shape s(projected);
                    int left = std::max(0, int(std::ceil((s.x0 - origin.x - ex) / pitch))),
                        right = std::min(side - 1, int(std::floor((s.x1 - origin.x + ex) / pitch)));
                    int lo = std::max(0, int(std::ceil((s.y0 - origin.y - ey) / pitch))),
                        hi = std::min(height - 1, int(std::floor((s.y1 - origin.y + ey) / pitch)));
                    if (type == 3 && projected.v[6] == 0 && projected.v[14] == 0) {
                        // 等宽光柱以两对边界求逐行覆盖，避免在整块包围盒逐点采样。
                        double padAxis = pad * (std::abs(s.si) + std::abs(s.co));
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
                            const double half = projected.v[15] * .5; // 与 Shape::hit 的光柱半宽一致
                            clip(-s.si, -dx * s.si + dy * s.co, -half - padAxis, half + padAxis);
                            if (a <= b)
                                rows[y] &= ~range(int(std::ceil(a)), int(std::floor(b)));
                        }
                        return;
                    }
                    if (type==4 || type==9 || type==11 || ((type==1 || type==2) && right-left>=8)) {
                        projectConvex(rows,s,origin,ex,ey,left,right,lo,hi);
                        return;
                    }
                    // 同层已被占用的像素不会再变为可通行。跳过重叠形状的重复九点检查。
                    if (left > right || lo > hi) return;
                    auto columns = range(left, right);
                    for (int y = lo; y <= hi; ++y) {
                        if (!(rows[y] & columns)) continue;
                        for (int x = left; x <= right; ++x) {
                            if (!(rows[y] & (Bits(1) << x))) continue;
                            double px = origin.x + pitch * x, py = origin.y + pitch * y;
                            bool hit = false;
                            for (int u : {0,-1,1}) {
                                if (hit) break;
                                for (int v : {0,-1,1})
                                    if (s.hit(px + ex * u, py + ey * v)) {
                                        hit = true;
                                        break;
                                    }
                            }
                            if (hit)
                                rows[y] &= ~(Bits(1) << x);
                        }
                    }
                };
                auto [ex, ey] = forecastPadding(m, t, margin);
#ifdef REFUGE_ROOM
                // 减速趋零的时刻最不可靠。允许弹还停在原处，也允许它沿旧方向
                // 缓慢前进一段。只扩大预测区域，绝不写入下一次起动的速度或时点。
                if (m.arc.acceleration < 0 && !m.arc.restartAt) {
                    double left = t + 1 + m.arc.speed / m.arc.acceleration;
                    if (left > 0) {
                        double half = std::min(12., left) * .5 / m.arc.speed;
                        cx += half*m.vx; cy += half*m.vy;
                        ex += half*std::abs(m.vx); ey += half*std::abs(m.vy);
                    }
                }
#endif
                const double pad = margin + .5 * pitch;
#ifdef REFUGE_ROOM
                // 未知时点和只知道创建时点的提示都保留通行能力。
                if (!phase && ((warning && (r[17] == 2 || r[17] == 4)) || (type==3 && m.growth>0 && !r[11]))) {
                    if constexpr (pitch == 1 && side > 1) {
                        // 可见光路到期后不宜原地等待。取消停留优惠，按同一套安全区余量计费。
                        if (type == 3 && warning && r[17] == 4) {
                            project(room[j], pad + holdMargin, pad + holdMargin, pad + holdMargin);
                            if (lineClear.empty()) {
                                Rows clear;
                                clear.fill(range(0, side - 1));
                                lineClear.assign(horizon, clear);
                            }
                            project(lineClear[j], ex, ey, pad);
                        }
                    }
                    project(reliable[j], ex, ey, pad);
                    continue;
                }
                // 误差很大的远期投影只软化外圈。连续两次位移一致时仍保留弹体本身，
                // 避免快速直线弹的中心在下一批输入处突然变成空地。
                if (r[12] == 0 && type <= 2 && uncertain(m, t - delay - 1, delay)) {
                    project(reliable[j], ex, ey, pad);
                    if (m.steadyVelocity)
                        project(free[j], pad, pad, pad);
                    continue;
                }
                if constexpr (pitch == 1 && side > 1)
                    project(room[j], pad + holdMargin, pad + holdMargin, pad + holdMargin);
                // 沿途运动不稳定时，把扩大的部分计入远期风险，保留原判定的硬约束。
                if (m.jitter.x || m.jitter.y) {
                    project(reliable[j], ex, ey, pad);
                    if (t > delay + REFUGE_REFRESH || (type != 0 && type != 2) || r[8] || m.vr) {
                        project(free[j], pad + t * std::abs(m.uncertaintyX),
                                pad + t * std::abs(m.uncertaintyY), pad);
                        continue;
                    }
                }
#endif
                project(free[j], ex, ey, pad);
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
    static constexpr int review = 3;
    int observations = 0, earlyUpdates = 0;
    bool needsMotion() const {
        return pending.size() <= delay || observations % review == 0;
    }
    static Point advance(Point p, Input a) { return playerMotion.step(p, a.x, a.y, a.focus); }
    using Grid = std::array<int16_t, stride * (height + 16)>;
    std::vector<Grid> values;
    static constexpr int wall = 28000;
    static int index(int x, int y) { return offset + y * stride + x; }
#ifdef REFUGE_ROOM
    // 已有可停留的落点时，短距离微调比换到远处另一条等价的缝便宜。
    static constexpr int slowAxis = 3, slowDiagonal = 3, fastAxis = 15, fastDiagonal = 15;
    static constexpr int changeScale = 2;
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
    // 只认本次观测到的击破目标。时符、旧观测缺少标志、目标消失时均不向板中牵引。
    static constexpr double aimGain = .75;
    static constexpr int aimCap = 64, borderWidth = 8, borderCap = 3;
    struct Aim {
        bool active = false;
        double x = 0, halfWidth = 0;
        int cost(double px) const {
            if (!active)
                return 0;
            const double miss = std::max(0., std::abs(px - x) - halfWidth);
            return std::min(aimCap, int(std::round(miss * aimGain)));
        }
    } aim;
    bool aimEnabled = true;
    int aimedUpdates = 0;
    static Aim observedAim(const std::unordered_map<int64_t, Moving> &motion, Point start) {
        for (const auto &entry : motion) {
            const auto &r = entry.second.row.v;
            if (r[12] == 5 && r[17] == 1 && r[11] == 1 && r[5] > start.y &&
                std::abs(r[4]) <= 192 + r[6] && r[5] <= 224 + r[7])
                return {true, r[4], r[6]};
        }
        return {};
    }
    // 仅在最后几像素为少一个退让方向加少量费用，不指定固定横坐标或高度。
    static int borderCost(double remaining) {
        const double lost = std::clamp(1. - remaining / borderWidth, 0., 1.);
        return int(std::round(borderCap * lost * lost));
    }
    int lateralCost(double x) const { return aim.cost(x) + borderCost(184 - std::abs(x)); }
    static int verticalCost(double y) { return borderCost(std::min(y + 208, playerMotion.top - y)); }
    // 缝宽变化仍比较三帧后的同一截面。路过一个点所需的时机容差由另一组参数决定。
    static constexpr int timing = 3, maxTiming = 7, timingCap = 600;
    static constexpr int passTiming = 1, maxPassTiming = 2, passCap = 56;
    static constexpr double passBegin = .55, passFull = .80;
    double crossing = 0;
    int softCap = timingCap;
    static int timingRadius(int t, double through = 0) {
        int dwell = timing + (maxTiming - timing) * (delay + t + 1) / (delay + horizon);
        int pass = t < horizon / 2 ? passTiming : maxPassTiming;
        return int(std::round(dwell + through * (pass - dwell)));
    }
    // 横移通道逐渐封闭时，减小路过同一点所要求的时机容差。
    // 对原地停留的额外优惠仍由 holdMask 独立检查，不随通过容差放宽。
    template <class Safety>
    static typename Safety::Rows steadyMask(const Safety &area, int t, double through = 0) {
        const int r = timingRadius(t, through);
        const int first = std::max(0, t - r), last = std::min(t + r, horizon - 1);
        auto steady = area.free[first];
        for (int j = first + 1; j <= last; ++j)
            for (int y = 0; y < Safety::height; ++y)
                steady[y] &= area.free[j][y];
        if (!area.lineClear.empty())
            for (int y = 0; y < Safety::height; ++y)
                steady[y] &= area.lineClear[t][y];
        return steady;
    }
    // 只给相邻切片中同一个像素都留有实体余量的位置减费。原有的可站掩码、
    // 站位、缝宽和收窄费用照常生效，不能用停留优惠跨过墙或在压下来的弹排中抢穿。
    static constexpr int holdRadius = 4, holdCap = 4;
    static LocalSafety::Rows holdMask(const LocalSafety &area, int t) {
        auto mask = area.room[t];
        for (int j = std::max(0, t - holdRadius); j <= std::min(horizon - 1, t + holdRadius); ++j)
            if (j != t)
                for (int y = 0; y < height; ++y)
                    mask[y] &= area.room[j][y];
        return mask;
    }
    // 在含方向误差的安全区内，逐格测量到边界还可容纳多少圈。
    // 以 10 格为软目标，狭窄区域仍可走。它和决定能否通行的硬余量相互独立。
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
#if defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
                    // 每 8 格正好是行掩码中的一个字节，避免逐圈移位两个 128 位字。
                    count += bytes[reinterpret_cast<const unsigned char *>(&row[y])[x / 8]];
#else
                    count += bytes[uint8_t(row[y] >> x)];
#endif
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
    // 同一组 16 个深度同时索引费用的低、高字节，交错还原 16 位整数。
    static Lane depthCosts(const uint8_t *depth) {
        static_assert(clearance <= 16, "深度表超出单次查表范围");
        static constexpr auto table = []() constexpr {
            std::array<uint8_t, 32> a{};
            for (int i = 0; i < clearance; ++i) {
                a[i] = uint8_t(edgeCost(i));
                a[i + 16] = uint8_t(edgeCost(i) >> 8);
            }
            return a;
        }();
        auto indices = _mm_loadu_si128(reinterpret_cast<const __m128i *>(depth));
        auto bytes = _mm256_loadu_si256(reinterpret_cast<const __m256i *>(table.data()));
        auto pair = _mm256_shuffle_epi8(bytes, _mm256_broadcastsi128_si256(indices));
        auto lo = _mm256_castsi256_si128(pair), hi = _mm256_extracti128_si256(pair, 1);
        return (Lane)_mm256_set_m128i(_mm_unpackhi_epi8(lo, hi), _mm_unpacklo_epi8(lo, hi));
    }
#else
    using Lane = uint16_t;
    static constexpr Lane laneBits = 1;
    static Lane depthCosts(const uint8_t *depth) { return uint16_t(edgeCost(*depth)); }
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
    template <int axis> static bool widths(const Plane &q, Plane &w, Edges &edge) {
        Lane wide{}, thin{};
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
                Lane open = nonzero(sum);
                Lane narrow = (sum - uint16_t(gate)) >> 15;
                wide |= open & ~narrow & uint16_t(1);
                thin |= open & narrow;
                store(edge.lo, i, open & uint16_t(one));
                store(edge.hi, i, open & uint16_t(one));
            }
        // 全图没有宽窄交界时，两侧都保持原系数。
#if defined(__AVX2__) && (defined(__GNUC__) || defined(__clang__)) && !defined(REFUGE_SCALAR)
        auto a = (__m256i)wide, b = (__m256i)thin;
        return !_mm256_testz_si256(a, a) && !_mm256_testz_si256(b, b);
#else
        return wide && thin;
#endif
    }
    // 横穿用纵截面，竖穿用横截面。连续的窄格合为一条缝，按其平均
    // 有效宽度计算系数。只在走出窄段、进入宽区的那条有向边上扣一次。
    template <int axis> static bool exits(const Plane &q, Edges &edge) {
        Plane w;
        if (!widths<(axis == 1 ? stride : 1)>(q, w, edge))
            return false;
        constexpr int length = axis == 1 ? side : height;
        for (int line = 0; line < (axis == 1 ? height : side); ++line) {
            const int origin = axis == 1 ? index(0, line) : index(line, 0);
            int i = origin;
            int start = i, total = 0, count = 0;
            for (int k = 0; k <= length; ++k, i += axis) {
                int width = k == length ? 0 : w[i];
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
        return true;
    }
    // 逐格向两侧取值，系数只影响出口以后的像素。穿过多条缝时相乘。
    template <int axis, bool add, bool attenuate = true> static void spread(const Plane &input, const Edges &edge, Plane &output) {
        for (int y = 0; y < height; ++y)
            for (int x = 0; x < side; x += lanes) {
                int i = index(x, y);
                Lane lo = Lane{} + uint16_t(one), hi = lo, s = load(input, i);
                for (int k = 1; k <= radius; ++k) {
                    int a = i - k * axis, b = i + k * axis;
                    if constexpr (attenuate) {
                        lo = scale(lo, load(edge.lo, a));
                        hi = scale(hi, load(edge.hi, b));
                        s += scale(lo, load(input, a)) + scale(hi, load(input, b));
                    } else {
                        // 没有收窄出口时只有墙会截断传播，无需定点乘法。
                        lo &= load(edge.lo, a);
                        hi &= load(edge.hi, b);
                        s += (nonzero(lo) & load(input, a)) + (nonzero(hi) & load(input, b));
                    }
                }
                if (add)
                    s += load(output, i);
                store(output, i, s & nonzero(load(edge.hi, i)));
            }
    }
    // 两种传播次序都经过窄口折减。低于满面积 1/8 时增加二次费用，
    // 0、1/16、1/8 处的附加值分别为 64、16、0。宽区仍沿用原来的移动费用。
    static constexpr int smallArea = full / 8;
    static Lane areaCost(Lane mass) {
        static_assert(6 * full + full / 2 < 65536 && 32 * smallArea + smallArea / 2 < 65536,
                      "面积费用超出向量范围");
        Lane base = (uint16_t(6 * full + full / 2) - mass * uint16_t(6)) / uint16_t(full);
        Lane missing = uint16_t(smallArea) - minCost(mass, Lane{} + uint16_t(smallArea));
        Lane fraction = (missing * uint16_t(32) + uint16_t(smallArea / 2)) / uint16_t(smallArea);
        return base + ((fraction * fraction + uint16_t(8)) >> 4);
    }
    struct PixelRoom {
        Plane q{}, tmp{}, mass{};
        Edges x{}, y{};
        // 只读本帧已有的像素代价。它已经包含可到达的未来代价，
        // 近处即将关闭的通路也会缩窄。正分表示可站，墙恒为零。
        static constexpr uint16_t quality(int z) {
            if (z >= wall)
                return 0;
            int denominator = halfScoreCost + z;
            return uint16_t(std::max(1, (pixel * halfScoreCost + denominator / 2) / denominator));
        }
        void update(Grid &v) {
            // 墙和饱和费用都在表内。普通像素每次更新只查一次表，省去逐像素除法。
            static constexpr auto qualityAt = []() constexpr {
                std::array<uint8_t, wall + 1> table{};
                for (int i = 0; i <= wall; ++i)
                    table[i] = uint8_t(quality(i));
                return table;
            }();
            for (int j = 0; j < height; ++j)
                for (int k = 0; k < side; ++k) {
                    int i = index(k, j), z = v[i];
                    q[i] = qualityAt[z];
                }
            bool narrowX = exits<1>(q, x);
            bool narrowY = exits<stride>(q, y);
            // 横后纵和纵后横各积一次。两条路径都被墙隔断时贡献为零。
            if (!narrowX && !narrowY) {
                spread<1, false, false>(q, x, tmp);
                spread<stride, false, false>(tmp, y, mass);
                spread<stride, false, false>(q, y, tmp);
                spread<1, true, false>(tmp, x, mass);
            } else {
                spread<1, false>(q, x, tmp);
                spread<stride, false>(tmp, y, mass);
                spread<stride, false>(q, y, tmp);
                spread<1, true>(tmp, x, mass);
            }
            for (int j = 0; j < height; ++j)
                for (int k = 0; k < side; k += lanes) {
                    int i = index(k, j);
                    const Lane z = *reinterpret_cast<const Lane *>(v.data() + i);
                    Lane sum = z + areaCost(load(mass, i));
                    *reinterpret_cast<Lane *>(v.data() + i) =
                        z == uint16_t(wall) ? z : minCost(sum, Lane{} + uint16_t(27500));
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
    // 从该格出发最多还能连续站立几层，含本层。终点层、屏外和墙均为零。
    // 与折扣、饱和及面积费用分开回推，当前可站但下一层无路的格子只剩 1。
    std::vector<Grid> spanLeft;
    std::vector<Field> fieldSpan;
    int shortHorizons = 0;
    template <bool coarse>
    Lane continuation(const int16_t *next, Lane ok) const {
        auto take = [next](int d) { return *reinterpret_cast<const Lane *>(next + d); };
        auto longer = [](Lane a, Lane b) -> Lane { return a > b ? a : b; };
        Lane best = take(0);
        auto both = [&](int d) { best = longer(best, longer(take(d), take(-d))); };
        if constexpr (coarse) {
            both(1);
            both(fieldStride);
        } else {
            for (int d : {slow, fast}) {
                both(d);
                both(stride * d);
            }
            for (int d : {sd, fd}) {
                both((stride + 1) * d);
                both((stride - 1) * d);
            }
        }
        return ok & (best + uint16_t(1));
    }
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
    // 远处仍按同一套像素安全区打分。每次更新只补齐逐帧网格没有覆盖的切片。
    static constexpr int surveyPeriod = 12, surveyCount = 14;
    static constexpr int reused = std::min(horizon / surveyPeriod, surveyCount);
    using Tail = SafetyGrid<FieldSafety::side, FieldSafety::height, FieldSafety::pitch,
                            FieldSafety::Bits, surveyPeriod, surveyCount - reused, reused * surveyPeriod>;
    std::vector<uint16_t> reserve = std::vector<uint16_t>(fieldSize);
    // 只保留本局最近几次更新中，首个可控切片的空间损失。每局随规划器重置。
    std::vector<double> recentLoss = std::vector<double>(fieldSize);
    static constexpr double recentDecay = .85, recentLimit = .4, recentScale = 110.;
    double constrained = 0;
    double startY = 0;
    bool exposed = false;

    // 保留属于任一连续 8 格宽通道的像素。两次投影中都必须能横移。
    static FieldSafety::Bits longRuns(FieldSafety::Bits row) {
        auto starts = row & (row >> 1);
        starts &= starts >> 2;
        starts &= starts >> 4;
        auto covered = starts | (starts << 1);
        covered |= covered << 2;
        return covered | (covered << 4);
    }
    // 越靠近上方发弹源，观察到威胁后可用的反应时间通常越短。
    // 下方留出无需调整的空间。高位只增加像素费，不裁掉可走通道。
    static constexpr int lowBandTop = -144, heightStep = 6;
    static int heightCost(double y) {
        return int(std::round(std::max(0., y - lowBandTop) / heightStep));
    }
    int rowCost(double y) const {
        // 有足够长的横移通道时，少做无必要的纵向调整。通道变短就放开。
        const double keep = std::max(0., 1. - 4. * constrained);
        // 高位接管时，往下场退让不能同时支付保持原高度的费用。
        // 低位照旧惩罚上下晃动，退路被弹幕截断时仍由像素危险分选路。
        const double anchor = exposed ? std::min(startY, double(lowBandTop + height)) : startY;
        const double drift = std::max({0., y-startY, anchor-y});
        return verticalCost(y) + heightCost(y) + int(std::round(keep * std::min(28., drift * .84)));
    }
    void scoreReserve(const FieldSafety &all, const Tail &tail) {
        constexpr int W = FieldSafety::side, H = FieldSafety::height;
        constexpr int left = (192 - 184) / 4, right = (192 + 184) / 4, bottom = (224 - 208) / 4;
        const int top = int((playerMotion.top - all.origin.y) / FieldSafety::pitch);
        auto slice = [&](int j, bool reliable) -> const FieldSafety::Rows & {
            if (j < reused) {
                int t = (j + 1) * surveyPeriod - 1;
                return reliable ? all.reliable[t] : all.free[t];
            }
            return reliable ? tail.reliable[j - reused] : tail.free[j - reused];
        };

        // 在下方 112 像素内量持续开放的横向空间。收紧立即响应，放宽逐次恢复，
        // 避免一排弹刚过便退回底部。只记本局上一次更新的通道损失比例。
        constexpr int band = 112 / FieldSafety::pitch + 1;
        int lost = 0;
        for (int y = bottom; y < bottom + band; ++y) {
            auto span = longRuns(slice(2, false)[y] & slice(3, false)[y]);
            auto missing = all.board[y] & ~span;
            lost += __builtin_popcountll(uint64_t(missing)) + __builtin_popcountll(uint64_t(missing >> 64));
        }
        const double loss = double(lost) / (band * (right - left + 1));
        constrained = std::max(constrained * .94, std::clamp((loss - .12) * 2., 0., 1.));

        // 统计各格在不同切片上能留出 0、4、8 像素余量的次数。远处的方向误差也
        // 影响宽裕程度，但不把远期的模糊预测变成当下的墙。
        std::fill(reserve.begin(), reserve.end(), 0);
        for (int j = 0; j < surveyCount; ++j) {
            auto z = slice(j, false);
            const auto &certain = slice(j, true);
            for (int y = 0; y < H; ++y)
                z[y] &= certain[y];
            auto inner = FieldSafety::erode(z, 1), deep = FieldSafety::erode(inner, 1);
            for (int y = bottom; y <= top; ++y) {
                for (int x = 0; x < W; x += lanes) {
                    auto bit = [x](FieldSafety::Bits row) -> Lane {
                        return nonzero((Lane{} + uint16_t(row >> x)) & laneBits) & uint16_t(1);
                    };
                    auto p = reserve.data() + (y + 1) * fieldStride + x + 1;
                    *reinterpret_cast<Lane *>(p) += bit(z[y]) + bit(inner[y]) + bit(deep[y]);
                }
            }
        }
        // 用二维前缀和计算每个落点周围的可用空间。横向按板内面积归一化，
        // 仅在横移受阻时计入纵向退路损失。两种分辨率读取同一格的附加分。
        struct Prefix {
            int sum[H + 1][W + 1]{};
            int box(int l, int lo, int r, int hi) const {
                return sum[hi][r] - sum[lo][r] - sum[hi][l] + sum[lo][l];
            }
        } forecast, current;
        const auto &now = all.free[0];
        auto inner = FieldSafety::erode(now, 1), deep = FieldSafety::erode(inner, 1);
        for (int y = bottom; y <= top; ++y) {
            int row = 0, first = 0;
            for (int x = left; x <= right; ++x) {
                row += reserve[(y + 1) * fieldStride + x + 1];
                first += int((now[y] >> x) & 1) + int((inner[y] >> x) & 1) + int((deep[y] >> x) & 1);
                forecast.sum[y + 1][x + 1] = forecast.sum[y][x + 1] + row;
                current.sum[y + 1][x + 1] = current.sum[y][x + 1] + first;
            }
        }
        constexpr int radius = 12, diameter = 2 * radius + 1;
        // 直接使用本局安全区的横向通道损失，空旷时保留原有的停留与微调习惯。
        crossing = std::clamp((constrained - passBegin) / (passFull - passBegin), 0., 1.);
        softCap = int(std::round(timingCap + (passCap - timingCap) * crossing));
        const double retreat = constrained * constrained * (.5 + (.95 - .5) * crossing);
        for (int y = bottom; y <= top; ++y) {
            int lo = std::max(y - radius, bottom), hi = std::min(y + radius, top) + 1;
            double missing = (diameter - (hi - lo)) * retreat / diameter;
            for (int x = left; x <= right; ++x) {
                int l = std::max(x - radius, left), r = std::min(x + radius, right) + 1;
                int i = (y + 1) * fieldStride + x + 1;
                int full = (r - l) * (hi - lo) * 3;
                int open = forecast.box(l, lo, r, hi);
                double risk = double(full * surveyCount - open) / (full * surveyCount);
                // 刚刚腾出的空白不能立刻抵消连续多次的狭窄。只影响软分，不更改弹速或硬判定。
                double latest = 1. - double(current.box(l, lo, r, hi)) / full;
                double &recent = recentLoss[i];
                recent = recentDecay * recent + (1. - recentDecay) * latest;
                double unstable = recentScale * std::max(0., recent - recentLimit);
                double space = risk * (.05 + .95 * constrained) + missing;
                reserve[i] = uint16_t(std::round((36 + 4 * crossing) * space + unstable));
                // 同一位置反复落入预测波次时，单帧的空白仍不适合停留。
                if (repeatPulse) {
                    int exposure = 0;
                    for (int t = 0; t < horizon; t += 3)
                        exposure += patternCost[t][i] >= pulseCost;
                    reserve[i] += exposure * 18;
                }
                if (fronts.until >= 0 && observations - 1 <= fronts.until)
                    reserve[i] += uint16_t(fronts.cost(x * 4 - 192, y * 4 - 224, observations - 1));
            }
        }
    }
    BeamCycle cycle;
    BeamPreparation preparation;
    PulseStream pulses;
    ConvergingFronts fronts;
    AimedStream stream;
    std::vector<Field> patternCost;
    static constexpr int pulseCost = 220;
    bool repeatPulse = false;
    int pulseUpdates = 0;
    // 已出现的宽光束可能随载体沿轴线移动。按撤出光带所需的横向距离给两侧
    // 计软费用，不假定未来平移方向、速度或时长。实际封路仅使用到期的矩形。
    void visibleBeams(const std::unordered_map<int64_t, Moving> &motion) {
        preparation.zones.clear();
        for (const auto &e : motion) {
            const auto *r = e.second.row.v;
            if (r[3] != 11 || r[12] != 3 || r[17] != 3)
                continue;
            const double a = r[8] * pi / 180;
            const Point axis{std::cos(a), std::sin(a)};
            const Point source{r[4] - r[6] * axis.x, r[5] - r[6] * axis.y};
            // 腾出一个半宽需要的时间也要留在规划窗口内，真实封路时间不提前。
            const int lead = int(std::ceil(r[7] / playerMotion.slow));
            preparation.zones.push_back({source, axis, 2 * r[6], r[7], int(r[16]) - lead, e.second.until});
        }
    }
    // 从最后一帧实况生成全场风险层。预测尚未出现的波次只增加费用，不能封死退路。
    void patternRisk(FieldSafety &all, LocalSafety &area, int tick) {
        patternCost.clear();
        repeatPulse =
            std::any_of(pulses.recent.begin(), pulses.recent.end(), [tick](const auto &s) { return s.ready(tick); });
        const bool aimed = stream.active(tick);
        preparation.updates += !preparation.zones.empty();
        if (!repeatPulse && !cycle.period && !aimed && preparation.zones.empty())
            return;
        pulseUpdates += repeatPulse;
        patternCost.resize(horizon);
        for (int t = 0; t < horizon; ++t) {
            const int lead = delay + t + 1;
            auto &plane = patternCost[t];
            // 同一处多个来源重合时取最大值，避免将正在飞行的同一颗弹重复计费。
            auto mark = [&](int y, int left, int right, int fee) {
                int l = std::max(0, left), r = std::min(FieldSafety::side - 1, right);
                if (l > r)
                    return;
                all.reliable[t][y] &= ~FieldSafety::range(l, r);
                for (int x = l; x <= r; ++x) {
                    auto &v = plane[(y + 1) * fieldStride + 1 + x];
                    v = std::max<int>(v, fee);
                }
                // 与 fieldIndex 对齐，将同一组低置信格映回近处逐像素安全区。
                int lo = int(std::ceil(y * 4 - 226 - area.origin.y));
                if (lo >= height || lo + 4 <= 0)
                    return;
                int first = int(std::ceil(l * 4 - 194 - area.origin.x));
                auto cells = LocalSafety::range(first, first + 4 * (r - l + 1) - 1);
                for (int j = std::max(0, lo); j < std::min(height, lo + 4); ++j)
                    area.reliable[t][j] &= ~cells;
            };
            auto disk = [&](Point origin, Point velocity, int age, double radius, int fee) {
                double cx = origin.x + velocity.x * age, cy = origin.y + velocity.y * age;
                if (std::abs(cx) > 192 + radius || std::abs(cy) > 224 + radius)
                    return;
                int lo = std::max(0, int(std::ceil((cy - radius + 224) / 4)));
                int hi = std::min(FieldSafety::height - 1, int(std::floor((cy + radius + 224) / 4)));
                for (int y = lo; y <= hi; ++y) {
                    double dx = std::sqrt(std::max(0., sq(radius) - sq(y * 4 - 224 - cy)));
                    mark(y, int(std::ceil((cx - dx + 192) / 4)), int(std::floor((cx + dx + 192) / 4)), fee);
                }
            };
            for (const auto &z : preparation.zones) {
                if (lead < z.remaining || (z.until > 0 && lead >= z.until)) continue;
                for (int y=0; y<FieldSafety::height; ++y) {
                    double dy=4*y-224-z.center.y;
                    for (int x=0; x<FieldSafety::side; ++x) {
                        double dx=4*x-192-z.center.x;
                        double along=dx*z.direction.x+dy*z.direction.y;
                        double depth=z.width+4+preparation.profile.sweep*(along+z.length)
                                     -std::abs(dx*z.direction.y-dy*z.direction.x);
                        if (depth>0 && std::abs(along)<=z.length+4)
                            mark(y,x,x,90+int(std::min(700.,2*depth)));
                    }
                }
            }
            if (cycle.period) {
                const auto &mask = cycle.forecast(lead + tick % BeamCycle::step);
                for (int y = 0; y < FieldSafety::height; ++y)
                    for (uint64_t row = mask[y / 2]; row; row &= row - 1) {
                        int x = __builtin_ctzll(row) * 2;
                        mark(y, x, x + 1, 48);
                    }
            }
            // 用已观测的射线估计弹列覆盖范围。软余量允许从已散开的弹间穿过。
            if (aimed)
                for (const auto &ray : stream.shots)
                    disk(ray.origin, ray.velocity, tick - ray.tick + lead, 7, 12);
            if (repeatPulse)
                for (const auto &s : pulses.recent) {
                    if (!s.ready(tick))
                        continue;
                    // 未见的新弹只估计短期占用，避免匀速延长到另一侧板边。
                    for (int age = tick - s.tick + lead - s.interval; age >= 0; age -= s.interval)
                        if (age <= 30)
                            disk(s.origin, s.velocity, age, s.radius + 2, pulseCost);
                }
        }
    }

    // 用已经瞄准的射线估计沿原路折返遇到的弹列，
    // 只给对应的像素加费。硬占用、可延续性和原有操作费用全部照常生效。
    void streamRisk(Point start, const LocalSafety &area, int tick) {
        auto &s = stream;
        if (!s.active(tick))
            return;
        ++s.priced;
        // 横向可用空间还要扣掉持续来弹的区域。瞬间刚刚打开的小洞不适合折返。
        std::array<int, side> density{};
        for (int j = 0; j < std::min(15, horizon); j += 2)
            for (int dy = -10; dy <= 10; dy += 4)
                for (int x = 0; x < side; ++x)
                    density[x] += !(area.free[j][height / 2 + dy] & (Bits(1) << x));
        auto runway = [&](int sign) {
            int gap = 0;
            for (int d = 2; d <= 70; d += 2) {
                int x = LocalSafety::center + sign * d;
                if (std::abs(start.x + sign * d) > 184)
                    return d - 2;
                int t = std::min(horizon - 1, int(d / std::max(1., playerMotion.fast * playerMotion.rate)));
                int open = 0;
                for (int j = -4; j <= 4; j += 2)
                    open += bool(area.free[t][height / 2 + j] & (Bits(1) << x));
                if (open < 3 || density[x] > 13) {
                    if (++gap >= 3)
                        return d - 6;
                } else
                    gap = 0;
            }
            return 72;
        };
        int remaining = runway(s.direction), back = runway(-s.direction);
        if (s.until && (tick >= s.until || (start.x - s.edge) * s.direction >= -3 || remaining < 12)) {
            if ((start.x - s.startX) * s.direction >= 12 && back > remaining) {
                s.direction = -s.direction;
                ++s.turns;
            }
            s.until = 0;
            s.cooldown = tick + 105;
        }
        if (!s.until && tick >= s.cooldown) {
            if (remaining < 16 && back > remaining + 16) {
                s.direction = -s.direction;
                ++s.turns;
                s.cooldown = tick + 90;
            } else if (remaining >= 28 && remaining <= 48) {
                int distance = std::min(26, remaining - 10), clear = 0;
                for (int d = 1; d <= distance; ++d) {
                    int t = std::min(horizon - 1, int(d / std::max(1., playerMotion.fast * playerMotion.rate)));
                    int x = LocalSafety::center + s.direction * d;
                    if (density[x] > 8)
                        continue;
                    for (int dy = -6; dy <= 6; dy += 2) {
                        auto bit = Bits(1) << x;
                        clear += bool(area.free[t][height / 2 + dy] & area.reliable[t][height / 2 + dy] & bit);
                    }
                }
                if (clear * 100 >= distance * 7 * 84) {
                    s.startX = start.x;
                    s.edge = start.x + s.direction * distance;
                    s.until = tick + 24;
                    ++s.pulls;
                }
            }
        }
        for (int x = 0; x < FieldSafety::side; ++x) {
            double px = x * 4 - 192, ahead = s.direction * (px - start.x);
            double fee = 0;
            for (const auto &ray : s.shots) {
                double flight = (start.y - ray.origin.y) / ray.velocity.y;
                double left = flight - (tick - ray.tick);
                if (left < 0 || flight <= 0)
                    continue;
                double dx = std::abs(px - ray.origin.x - ray.velocity.x * flight);
                fee += .8 * std::max(0., 1 - dx / 10);
            }
            // 未到边时偏好小幅同向让位。到边前若整段足够疏，越久停在这段上，
            // 折返时需要穿越的未来狙弹越多。走出这段后撤销这项驻留费用。
            fee = std::min(6., fee) + std::clamp(-ahead * 1.5, 0., 15.);
            int column = std::clamp(LocalSafety::center + int(std::round(px - start.x)), 0, side - 1);
            fee += std::max(0, density[column] - 6) * 3;
            if (s.until)
                fee += std::clamp((s.edge - px) * s.direction * 3., 0., 42.);
            else
                fee += std::clamp((ahead - 12) * 1.3, 0., 45.);
            for (int y = 0; y < FieldSafety::height; ++y) {
                double vertical = std::min(36., std::abs(y * 4 - 224 - start.y) * 1.5);
                reserve[(y + 1) * fieldStride + x + 1] += uint16_t(std::round(fee + vertical));
            }
        }
    }
    void scoreField(const FieldSafety &all) {
        if (field.empty()) {
            field.resize(horizon + 1);
            fieldSpan.resize(horizon + 1);
            depths.resize(horizon);
            for (auto &grid : field)
                grid.fill(wall);
            for (int y = 0; y < FieldSafety::height; ++y)
                std::fill_n(field.back().data() + (y + 1) * fieldStride + 1, FieldSafety::side, 0);
        }
        std::array<uint16_t, FieldSafety::side> lateral;
        std::array<int, FieldSafety::height> vertical;
        for (int x = 0; x < FieldSafety::side; ++x)
            lateral[x] = lateralCost(all.origin.x + x * 4);
        for (int y = 0; y < FieldSafety::height; ++y)
            vertical[y] = rowCost(all.origin.y + y * 4);
        for (int t = horizon - 1; t >= 0; --t) {
            const auto mask = all.standable(t);
            auto steady = steadyMask(all, t, crossing);
            auto m1 = FieldSafety::erode(all.free[t], 1), m2 = FieldSafety::erode(m1, 1);
            auto s1 = FieldSafety::erode(steady, 1), s2 = FieldSafety::erode(s1, 1);
            for (int y = 0; y < FieldSafety::height; ++y) {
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
                    const uint16_t passOpen = std::min<int>(softCap, open);
                    const uint16_t passEasy = std::min<int>(softCap, easy);
                    Lane fee = Lane{} + uint16_t(vertical[y] + tight + softCap);
                    fee += *reinterpret_cast<const Lane *>(lateral.data() + x);
                    fee += *reinterpret_cast<const Lane *>(reserve.data() + i);
                    if (!patternCost.empty())
                        fee += *reinterpret_cast<const Lane *>(patternCost[t].data() + i);
                    fee -= (a & uint16_t(tight - open)) + (b & uint16_t(open - easy));
                    fee -= (c & uint16_t(softCap - passOpen)) + (d & uint16_t(passOpen - passEasy));
                    fee += ~maskAt(all.reliable[t]) & uint16_t(FieldSafety::distantCost);
                    *reinterpret_cast<Lane *>(fieldSpan[t].data() + i) =
                        continuation<true>(fieldSpan[t + 1].data() + i, ok);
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
                for (int t = 0; t <= horizon; ++t) {
                    values[t][i] = field[t][cellMap[i]];
                    spanLeft[t][i] = fieldSpan[t][cellMap[i]];
                }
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
    // 把换键和急停费用比较到下次更新再加一个反应窗口，防止只看见穿缝、没看见折返。
    static constexpr int keep = 32, look = std::min(horizon, refresh + delay);
    static constexpr int directionWindow = delay, fastHold = 6, diagonalEffort = 16;
    static constexpr int clusterCost = 64, shortCost = 36;
    struct Way {
        Point p;
        int spent = 0, age = 0;
        Input prev{};
        // 记住最近五次输入中每个轴最后一次非零的方向。斜向过渡或停一帧不抹去折返。
        int lastX = 0, lastY = 0, turns = 0;
        // 在一个反应窗口内累加方向向量。停顿只移出过期的输入，不能把折返变成起步。
        // 轴向用 10，斜向分量用 7。低速和高速同方向时计为直行。
        std::array<Input, directionWindow> history{};
        int cursor = 0, sumX = 0, sumY = 0, moving = 0, diagonal = 0;
        static int component(Input key) { return key.x && key.y ? 7 : 10; }
        void accumulate(Input key, int sign) {
            sumX += sign * component(key) * key.x;
            sumY += sign * component(key) * key.y;
            moving += sign * int(key.x || key.y);
            diagonal += sign * int(key.x && key.y);
        }
        int bend(Input key) const {
            if (!key.x && !key.y)
                return 0;
            // 累加 1 − cos(夹角)。两斜向点积的满值为 98，修正取整使同向费用严格为零。
            int full = 100 * moving - (key.x && key.y ? 2 * diagonal : 0);
            int projection = (sumX * key.x + sumY * key.y) * component(key);
            return (full - projection) / 8;
        }
        static int remember(int history, int direction) {
            return direction ? direction * 5 : history - (history > 0) + (history < 0);
        }
        void update(Input key) {
            accumulate(history[cursor], -1);
            history[cursor] = key;
            cursor = (cursor + 1) % directionWindow;
            accumulate(key, 1);
            lastX = remember(lastX, key.x);
            lastY = remember(lastY, key.y);
            // 12 个输入之间有 11 个相邻差分。排队前的虚拟静止键不算一次切换。
            constexpr int mask = (1 << (directionWindow - 1)) - 1;
            turns = ((turns << 1) | !same(prev, key)) & mask;
            age = same(prev, key) ? age + 1 : 1;
            prev = key;
        }
        int change(Input key) const {
            if (same(prev, key))
                return 0;
            int back = std::max(0, -lastX * key.x) + std::max(0, -lastY * key.y);
            // 保留紧挨着换键的费用。一次起步再停下很正常，从窗口内第三次变化起
            // 另按次数的平方计费，包括短停和切速，跨规划更新也不会把它们抹掉。
            int recent = __builtin_popcount(turns & 15);
            int cluster = std::max(0, __builtin_popcount(turns) - 1);
            return 4 * back + 16 * recent * recent + clusterCost * cluster * cluster;
        }
        // 回推按格估计移动成本。实际按键区分持续横拉、组合键以及尚未按稳就换向的操作。
        int inputCost(Input key, double through) const {
            const bool held = same(prev, key);
            const int shortfall = held ? 0 : std::max(0, 4 - age);
            const int changes = changeScale * (turn(prev, key, age) + change(key)) + shortCost * shortfall * shortfall;
            // 横向通道开放时也要记住刚才的方向，短停后立即折返仍有代价。
            const int curve = bend(key);
            int normal = toll(key) + changes + curve / 2;
            if (through == 0)
                return normal;
            int chord = key.x && key.y ? diagonalEffort * (held ? 1 : 3) : 0;
            int pass = (key.focus ? toll(key) : fastHold) + chord + 5 * shortfall * shortfall + curve + changes;
            return int(std::round(through * pass + (1. - through) * normal));
        }
        std::array<Input, refresh> keys{};
    };
    struct Option {
        int estimate, spent, from, cell;
        Input key;
        bool reserved = false;
        Point p;
    };
    // 先让分散在不同位置的可站像素各自竞争一个名额，再按全局成本补足。
    // 相邻帧错开半格，避免一直在同一条格线上合并候选。分组不改变落点、费用或可通行性。
    static constexpr int groupSize = 2 * FieldSafety::pitch, reservedCount = keep / 2;
    using Options = std::array<Option, 17 * keep>;
    static void reserveExits(Options &options, int count, Point start, int t) {
        constexpr int cols = FieldSafety::side, rows = FieldSafety::height;
        std::array<uint16_t, cols * rows> best{};
        std::array<int, 17 * keep> groups;
        int used = 0;
        const int shift = (t % 2) * (groupSize / 2);
        for (int k = 0; k < count; ++k) {
            const auto &o = options[k];
            const int x = int(o.p.x - start.x + cols * groupSize / 2 + shift) / groupSize;
            const int y = int(o.p.y - start.y + rows * groupSize / 2 + shift) / groupSize;
            const int g = std::clamp(y, 0, rows - 1) * cols + std::clamp(x, 0, cols - 1);
            auto &id = best[g];
            if (!id)
                groups[used++] = g;
            else if (options[id - 1].estimate <= o.estimate)
                continue;
            id = uint16_t(k + 1);
        }
        auto winner = [&](int g) -> Option & { return options[best[g] - 1]; };
        if (used > reservedCount)
            std::nth_element(groups.begin(), groups.begin() + reservedCount, groups.begin() + used,
                             [&](int a, int b) { return winner(a).estimate < winner(b).estimate; });
        for (int k = 0; k < std::min(used, reservedCount); ++k)
            winner(groups[k]).reserved = true;
    }
    // 复用安全区已经算好的边界距离，只保留按键搜索和松键容差用到的切片。
    static constexpr int precisionRadius = 7, releaseLook = 3;
    static constexpr int pathScale = 2, releaseScale = 4;
    using ClearanceSlice = std::array<ClearanceRows::Depth, height>;
    std::vector<ClearanceSlice> clearanceByTime;
    struct Offset { int x, y; };
    struct Reach { Offset one, two, three; };
    std::array<Reach, 18> reach;
    static int inputIndex(Input key) { return (key.focus ? 9 : 0) + 4 + key.x + 3 * key.y; }

    void preparePrecision() {
        clearanceByTime.resize(std::min(horizon, look + releaseLook));
        // 从实际机体的移动函数取位移。先乘帧数再取整，避免高速走两帧被算成十格。
        for (bool focus : {true, false})
            for (int y = -1; y <= 1; ++y)
                for (int x = -1; x <= 1; ++x) {
                    Input key{x, y, focus};
                    Point v = advance({0, 0}, key);
                    auto at = [&](int n) { return Offset{int(std::round(v.x * n)), int(std::round(v.y * n))}; };
                    reach[inputIndex(key)] = {at(1), at(2), at(3)};
                }
    }

    // 误差落点也受版边限位。越出精细窗口时查同一时刻的全屏安全区。
    struct PrecisionBounds {
        int left, right, bottom, top;
        explicit PrecisionBounds(Point origin)
            : left(int(std::round(-184 - origin.x))), right(left + 368),
              bottom(int(std::round(-208 - origin.y))), top(int(std::round(playerMotion.top - origin.y))) {}
    };
    int precisionCost(const LocalSafety &area, const PrecisionBounds &bounds, int t, int x, int y,
                      const Way &w, Input key) const {
        auto deficit = [&](int j, int px, int py) {
            px = std::clamp(px, bounds.left, bounds.right);
            py = std::clamp(py, bounds.bottom, bounds.top);
            int depth;
            if (unsigned(px) < side && unsigned(py) < height) {
                depth = clearanceByTime[j][py][px];
            } else {
                if (field.empty())
                    return 0;
                const int cell = fieldIndex(area.origin.x + px, area.origin.y + py);
                depth = std::max(0, (depths[j][cell] & 15) - 2);
            }
            const int missing = std::max(0, precisionRadius - depth);
            return missing * missing;
        };
        const int t1 = std::min(horizon - 1, t + 1), t2 = std::min(horizon - 1, t + 2);
        const int t3 = std::min(horizon - 1, t + releaseLook);
        const auto &next = reach[inputIndex(key)];
        int cost = 0;
        if (key.x || key.y) {
            // 同一走法快一帧、慢一帧时，经过的像素也应留有调整空间。
            const int behind = deficit(t, x - next.one.x, y - next.one.y);
            const int ahead = deficit(t, x + next.one.x, y + next.one.y);
            const int here = deficit(t, x, y);
            const int persistent = std::min(here, deficit(t2, x, y));
            cost = 2 * (2 * here + behind + ahead + persistent) / (key.focus ? 6 : 1);

            // 沿移动方向量可停的位置。当帧或两帧后不足五圈余量，这个点便不适合急停。
            // 每步只按沿途失去的停靠位置计费，开阔路段不会因移动得远而额外加费。
            int closed = 0;
            for (int i : {-12, -8, -4, 4, 8, 12}) {
                const int px = x + i * key.x, py = y + i * key.y;
                closed += deficit(t, px, py) > 4 || deficit(t2, px, py) > 4;
            }
            cost += pathScale * closed * closed * (key.focus ? 1 : 2) / 2;
        }
        if (same(w.prev, key) || (!w.prev.x && !w.prev.y))
            return cost;

        // 松键、减速和变向都按两次输入的位移差估计早切、晚切的落点。
        // 检查偏移刚出现和继续移动后的安全区。旧键只按过一帧时最多提前一帧。
        const auto &old = reach[inputIndex(w.prev)];
        const Offset one{old.one.x - next.one.x, old.one.y - next.one.y};
        const Offset two{old.two.x - next.two.x, old.two.y - next.two.y};
        int error = 0;
        for (int sign : {-1, 1}) {
            const Offset shift = sign < 0 && w.age == 1 ? one : two;
            error += 2 * deficit(t, x + sign * one.x, y + sign * one.y);
            error += deficit(t1, x + next.one.x + sign * shift.x, y + next.one.y + sign * shift.y);
            error += deficit(t3, x + next.three.x + sign * shift.x, y + next.three.y + sign * shift.y);
        }
        return cost + releaseScale * error / (w.prev.focus ? 8 : 3);
    }
    int escapes = 0;
    // 仅当首帧所有合法输入都在预测禁区中时，比较各方向重新进入安全区所需时间。
    // 一旦脱离就重算，绝不把脱困段当成完整的安全计划。
    void escape(Point p, const LocalSafety &area) {
        int earliest = horizon, cost = wall;
        Input best{};
        for (bool focus : {true, false})
            for (int dy = -1; dy <= 1; ++dy)
                for (int dx = -1; dx <= 1; ++dx) {
                    if (!focus && !dx && !dy)
                        continue;
                    Input key{dx, dy, focus};
                    Point q = p;
                    for (int t = 0; t < horizon && t <= earliest; ++t) {
                        q = advance(q, key);
                        int x = int(std::round(q.x - area.origin.x)), y = int(std::round(q.y - area.origin.y));
                        int z = unsigned(x) < side && unsigned(y) < height ? values[t][index(x, y)]
                                  : field.empty() ? wall : field[t][fieldIndex(q.x, q.y)];
                        if (z == wall)
                            continue;
                        if (t < earliest || z + toll(key) < cost) {
                            earliest = t;
                            cost = z + toll(key);
                            best = key;
                        }
                        break;
                    }
                }
        if (best.x || best.y)
            ++escapes;
        // 预测期内完全没有可见出口时只等一次短刷新，保留反应延迟。
        int n = earliest == horizon ? review : earliest + 1;
        pending.insert(pending.end(), std::min(n, refresh), best);
    }
    void trace(Point p, const LocalSafety &area) {
        const PrecisionBounds bounds(area.origin);
        std::array<Way, keep> active{}, next{};
        active[0].p = p;
        for (auto key : pending)
            active[0].update(key);
        Options options;
        std::array<uint8_t, side * height + fieldSize> seen{};
        int n = 1;
        for (int t = 0; t < look; ++t) {
            int count = 0, longest = 0;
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
                            int fee = w.spent + w.inputCost(key, crossing);
                            int z, tail, cell, spanFrames;
                            if (unsigned(x) < side && unsigned(y) < height) {
                                int i = index(x, y);
                                spanFrames = spanLeft[t][i];
                                z = values[t][i];
                                if (z == wall)
                                    continue;
                                tail = futureCost(values[t + 1].data() + i);
                                cell = y * side + x;
                            } else {
                                if (field.empty())
                                    continue;
                                int j = fieldIndex(q.x, q.y);
                                spanFrames = fieldSpan[t][j];
                                z = field[t][j];
                                if (z == wall)
                                    continue;
                                tail = farFuture(field[t + 1].data() + j);
                                cell = side * height + j;
                            }
                            // 只在可延续的安全区内计费。全场都无完整出口时保留最长安全前缀。
                            if (spanFrames < longest)
                                continue;
                            if (spanFrames > longest) {
                                longest = spanFrames;
                                count = 0;
                            }
                            // 通道宽时，慢速在 steadyMask 中已经要求较长的停留时间。
                            // 随通过容差放宽补回精度费用。涉及高速的操作始终按全额计算。
                            const bool slowStep = key.focus && w.prev.focus;
                            if (!slowStep || crossing > 0) {
                                const int effort = precisionCost(area, bounds, t, x, y, w, key);
                                fee += slowStep ? int(std::round(effort * crossing)) : effort;
                            }
                            // 回推中包含的远期费用只用于排序。
                            int spent = fee + z - std::min(z, tail);
                            options[count++] = {fee + z, spent, k, cell, key, false, q};
                        }
            }
            if (!t && longest < horizon)
                ++shortHorizons;
            if (!count) {
                if (t < refresh) {
                    ++noClearPlan;
                    if (t == 0)
                        escape(p, area);
                    else
                        pending.insert(pending.end(), active[0].keys.begin(), active[0].keys.begin() + t);
                    return;
                }
                break;
            }
            reserveExits(options, count, p, t);
            auto less = [](const Option &a, const Option &b) {
                return a.reserved != b.reserved ? a.reserved : a.estimate < b.estimate;
            };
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
#ifdef REFUGE_ROOM
            spanLeft.resize(horizon + 1);
#endif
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
        preparePrecision();
        PixelRoom room;
        std::array<Apertures, timing + 1> openings;
        std::array<uint16_t, side * height> extra{};
        if (!field.empty()) {
            boundary(area);
            for (int y = 0; y < height; ++y)
                for (int x = 0; x < side; ++x)
                    extra[y * side + x] = reserve[cellMap[index(x, y)]];
        }
        // 同一个窗口的所有切片共用这几组数，直接计入像素分。
        std::array<uint16_t, side> lateral{};
        std::array<int, height> vertical{};
        for (int i = 0; i < side; ++i)
            lateral[i] = lateralCost(area.origin.x + i);
        for (int i = 0; i < height; ++i)
            vertical[i] = rowCost(area.origin.y + i);
#endif
        for (int t = horizon - 1; t >= 0; --t) {
#ifdef REFUGE_ROOM
            if (!patternCost.empty())
                for (int y=0;y<height;++y)
                    for (int x=0;x<side;++x) {
                        int i=cellMap[index(x,y)];
                        extra[y*side+x]=reserve[i]+patternCost[t][i];
                    }
            const auto mask = area.standable(t);
            const ClearanceRows clearanceRows(area.free[t]);
            // 允许穿越时机有少量偏差，分数偏好前后几帧都能容身的缝。
            // 交集只影响软费用。当前能否站立仍按这一帧原有的掩码决定。
            auto steady = steadyMask(area, t, crossing);
            const ClearanceRows stableRows(steady);
            const auto hold = holdMask(area, t);
#else
            const auto &mask = area.free[t];
            auto a = LocalSafety::erode(mask, 1);
            auto b = LocalSafety::erode(a, 2);
            auto c = LocalSafety::erode(b, 3);
#endif
            for (int y = 0; y < height; ++y) {
#ifdef REFUGE_ROOM
                auto depthAt = clearanceRows.rowDepth(y);
                auto safeAt = stableRows.rowDepth(y);
                if (!field.empty())
                    fillEdges(t, y, depthAt, safeAt);
                if (t < int(clearanceByTime.size()))
                    clearanceByTime[t][y] = depthAt;
                if (!mask[y]) {
                    std::fill_n(values[t].data()+index(0,y), side, wall);
                    std::fill_n(spanLeft[t].data()+index(0,y), side, 0);
                    continue;
                }
#endif
                auto *row = values[t].data() + index(0, y);
                const auto *next = values[t + 1].data() + index(0, y);
#ifdef REFUGE_ROOM
                for (int x = 0; x < side; x += lanes) {
                    Lane fee = depthCosts(depthAt.data() + x) +
                               minCost(depthCosts(safeAt.data() + x), Lane{} + uint16_t(softCap));
                    Lane stable = nonzero((Lane{} + uint16_t(hold[y] >> x)) & laneBits);
                    Lane reliable = nonzero((Lane{} + uint16_t(area.reliable[t][y] >> x)) & laneBits);
                    fee = minCost(fee, (stable & uint16_t(holdCap)) | ~stable);
                    fee += ~reliable & uint16_t(LocalSafety::distantCost);
                    fee += *reinterpret_cast<const Lane *>(lateral.data() + x) + uint16_t(vertical[y]);
                    fee += *reinterpret_cast<const Lane *>(extra.data() + y * side + x);
                    Lane total = minCost(futureRow(next + x) + fee, Lane{} + uint16_t(27500));
                    Lane bits = Lane{} + uint16_t(mask[y] >> x);
                    Lane ok = nonzero(bits & laneBits);
                    int i = index(x, y);
                    *reinterpret_cast<Lane *>(spanLeft[t].data() + i) =
                        continuation<false>(spanLeft[t + 1].data() + i, ok);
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
            room.update(values[t]);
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
#ifdef REFUGE_ROOM
        // 稳定时沿用完整计划。每三个宿主帧只更新尚未锁定的安全区，
        // 仅在新观测使后缀失效时提前规划，反应期内的输入始终保留。
        if (pending.size() > delay && needsMotion()) {
            std::array<Point, refresh> suffix;
            Point q = p;
            int n = 0;
            for (auto key : pending) {
                q = advance(q, key);
                if (n >= delay)
                    suffix[n - delay] = q;
                ++n;
            }
            using Review = SafetyGrid<1, 1, 1, uint64_t, 1, refresh>;
            Review current(p, motion, level, margin, delay, lasers, suffix.data(), n - delay);
            for (int j = 0; j < n - delay; ++j)
                if (!current.free[j][0]) {
                    pending.resize(delay);
                    ++earlyUpdates;
                    break;
                }
        }
#endif
        ++observations;
        if (pending.size() == delay) {
            Point start = p;
            for (auto key : pending)
                start = advance(start, key);
            LocalSafety area(start, motion, level, margin, delay, lasers);
#ifdef REFUGE_ROOM
            aim = aimEnabled ? observedAim(motion, start) : Aim{};
            aimedUpdates += aim.active;
            FieldSafety all({0, 0}, motion, level, margin, delay, lasers);
            Tail tail({0, 0}, motion, level, margin, delay, lasers);
            startY = start.y;
            // 上半场开局时尽早利用空档下撤。回到下场后解除，避免清屏瞬间反复停步。
            exposed = startY > lowBandTop + height && (exposed || startY > 0 ||
                std::any_of(motion.begin(),motion.end(),[](const auto &item) {
                    const auto *r = item.second.row.v;
                    return (r[12]==3 || (r[12]<=2 && r[11]==1)) &&
                           std::abs(r[4])<=192+r[6] && std::abs(r[5])<=224+r[7];
                }));
            visibleBeams(motion);
            patternRisk(all, area, observations-1);
            scoreReserve(all, tail);
            streamRisk(start, area, observations-1);
            scoreField(all);
#endif
            choose(area, start);
        }
        auto now = pending.front();
        pending.pop_front();
        return advance(p, now);
    }
};

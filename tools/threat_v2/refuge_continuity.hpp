// 只接收当前和上一帧的观测。部分弹列以逐帧更换的短命实体表现持续运动，
// 扫掠线段只描述实体自身的运动，不能用它代替整列在两帧之间的位移。
struct RenewedTracks {
    static constexpr int pitch = 16, width = 40, height = 44;
    struct Node {
        Point p, velocity;
        double a, b, angle, turn;
        int next, age;
        bool used;
    };
    struct Layer {
        std::array<int, width * height> first{};
        std::vector<Node> nodes;
    } past, now;
    int matches = 0;
    static int bin(double p) { return int(std::floor(p / pitch)); }

    void begin() {
        std::swap(past, now);
        now.nodes.clear();
        now.first.fill(0);
    }
    void observe(const Row &row, std::unordered_map<int64_t, Moving> &motion) {
        const auto *r = row.v;
        // 细长物体的微小转角会让端点跨过整条缝，不根据中心配对推断其运动。
        if (r[3] != 6 || std::max(r[6], r[7]) > 3 * std::min(r[6], r[7]) || r[11] != 1 || r[12] != 0 ||
            std::abs(r[4]) > 300 || std::abs(r[5]) > 332 || std::abs(r[4] - r[18]) > .05 ||
            std::abs(r[5] - r[19]) > .05)
            return;
        int center = (bin(r[5]) + height / 2) * width + bin(r[4]) + width / 2;
        Node sample{{r[4], r[5]}, {}, r[6], r[7], r[8], 0, now.first[center], 1, false};
        double best = 16 * 16, second = best;
        Node *previous = nullptr;
        // 匹配一次即消费。相同形状交叉而难以分辨时，不用不确定的速度外推。
        for (int j = -1; j <= 1; ++j)
            for (int i = -1; i <= 1; ++i)
                for (int k = past.first[center + j * width + i]; k;) {
                    auto &p = past.nodes[k - 1];
                    k = p.next;
                    if (p.used || std::abs(p.a - r[6]) > .1 || std::abs(p.b - r[7]) > .1)
                        continue;
                    double dx = r[4] - p.p.x, dy = r[5] - p.p.y;
                    if (dx * dx + dy * dy > 256)
                        continue;
                    double turn = std::remainder(r[8] - p.angle, 360.);
                    if (std::abs(turn) > 12)
                        continue;
                    double cost = sq(dx - p.velocity.x) + sq(dy - p.velocity.y) + sq(turn - p.turn);
                    if (cost < best) {
                        second = best;
                        best = cost;
                        previous = &p;
                    } else
                        second = std::min(second, cost);
                }
        if (previous && second > best * 1.2 + .01) {
            auto &p = *previous;
            p.used = true;
            sample.velocity = {r[4] - p.p.x, r[5] - p.p.y};
            sample.turn = std::remainder(r[8] - p.angle, 360.);
            sample.age = best < 1 ? p.age + 1 : 2;
            if (sample.age >= 3 && best < 1 && sq(sample.velocity.x) + sq(sample.velocity.y) > .01) {
                ++matches;
                if (!motion.empty()) {
                    auto project = [&](int part) {
                        auto it = motion.find(int64_t(r[1]) * 65536 + part);
                        if (it == motion.end())
                            return;
                        auto &m = it->second;
                        if (m.row.v[12] || std::abs(m.row.v[4] - r[4]) > .1 || std::abs(m.row.v[5] - r[5]) > .1)
                            return;
                        m.flow = sample.velocity;
                        m.flowTurn = sample.turn;
                    };
                    project(int(r[2]));
                    if (r[2] != 0)
                        project(0);
                }
            }
        }
        now.nodes.push_back(sample);
        now.first[center] = int(now.nodes.size());
    }
};

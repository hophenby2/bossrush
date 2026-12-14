// 录像归因专用。与实际求解分开编译和运行，录像位置只用于此处的观测与查询。
#define REFUGE_LIBRARY
#define REFUGE_SCORED
#define REFUGE_ROOM
#define REFUGE_METRICS
#define REFUGE_REFRESH 15
#include "../threat_v2/refuge_kernel.cpp"

// 在 F 的实测位置上查询 F+1…F+30 的停留风险。保留 12 帧反应延迟，
// 最近可用的视野快照在 F-12 至 F-14。查询位置由已经走完的锁定段确定。
extern "C" int replay_stay_limit(double x, double y) {
    using namespace refuge;
    constexpr int horizon = 30;
    using Grid = SafetyGrid<1, 1, 1, uint64_t, 1, horizon>;
    const int now = driver.tick - 1;
    const auto &views = driver.measurements.views;
    for (auto it = views.rbegin(); it != views.rend(); ++it) {
        int lead = now - it->t;
        if (lead < LocalPlanner::delay)
            continue;
        std::unordered_map<int64_t, Moving> motion;
        for (const auto &m : it->visible)
            motion.emplace(int64_t(m.row.v[1]) * 65536 + int64_t(m.row.v[2]), m);
        Grid area({x, y}, motion, driver.level, driver.margin, lead, driver.phaseLasers);
        for (int k = 0; k < horizon; ++k)
            if (!area.free[k][0])
                return k;
        return horizon;
    }
    return -1;
}

// 视野评分的快照默认排除普通弹的显形阶段。归因时和安全区保持一致，
// 把此时已可见且有连续位移的普通弹也记入当前快照。历史快照不补写。
extern "C" int replay_reference_step(double x, double y, const double *rows, int count) {
    using namespace refuge;
    double discarded[2]{};
    const int now = driver.tick;
    refuge_observe(rows, count);
    refuge_step(x, y, discarded);
    auto &view = driver.measurements.views.back();
    if (view.t == now) {
        for (int i = 0; i < count; ++i) {
            const auto &r = reinterpret_cast<const Row *>(rows)[i];
            if (r.v[3] != 2 || r.v[11] || r.v[12] != 0 || r.v[16] != 1)
                continue;
            auto m = observedMotion(r, nullptr, 0);
            auto spread = directionPerceptionSpread({m.vx, m.vy});
            m.uncertaintyX = spread.x;
            m.uncertaintyY = spread.y;
            view.visible.push_back(m);
        }
    }
    return driver.localPlanner.stream.active(now);
}

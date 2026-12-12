#define REFUGE_LIBRARY
#define REFUGE_SCORED
#define REFUGE_ROOM
#define REFUGE_REFRESH 15
#include "refuge_kernel.cpp"
#include <cassert>
#include <cstdio>
#include <random>

using P = refuge::LocalPlanner;
using Safety = refuge::LocalSafety;

// 从观测起算，不能在反应延迟结束后把误差清零。转动弹道时误差方向一起转动。
void checkForecast() {
    using namespace refuge;
    assert(directionErrorDegrees == 1.);
    for (Point velocity : {Point{0, -3}, Point{-4, 0}, Point{3, 4}, Point{0, 0}}) {
        const auto spread = directionPerceptionSpread(velocity);
        assert(std::abs(spread.x * velocity.x + spread.y * velocity.y) < 1e-12);
        Moving m{};
        m.uncertaintyX = spread.x;
        m.uncertaintyY = spread.y;
        for (int t : {0, 13, 60}) {
            const Point pad = Safety::forecastPadding(m, t, 1.);
            assert(std::abs(pad.x - 1.5 - t * std::abs(velocity.y) * std::tan(pi / 180)) < 1e-12);
            assert(std::abs(pad.y - 1.5 - t * std::abs(velocity.x) * std::tan(pi / 180)) < 1e-12);
        }
    }
    struct Hint { double age, start, active, x, y, length, angle, rotationLeft, width; };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    auto &bullet = motion[0];
    auto &v = bullet.row.v;
    v[3] = 2;
    v[5] = 39;
    v[6] = v[7] = 2;
    v[11] = 1;
    bullet.vy = -3;
    Safety exact({0, 0}, motion, 33, 1, 12, lasers);
    bullet.uncertaintyX = directionPerceptionSpread({0, -3}).x;
    Safety fuzzy({0, 0}, motion, 33, 1, 12, lasers);
    for (int sign : {-1, 1}) {
        const auto near = Safety::Bits(1) << (Safety::center + sign * 4);
        const auto far = Safety::Bits(1) << (Safety::center + sign * 5);
        assert(exact.free[0][32] & near);
        assert(!(fuzzy.free[0][32] & near));
        assert(fuzzy.free[0][32] & far);
    }
    // 观测到了静止弹。即便方向误差为零，也不应在判定打开前把弹心当成空地。
    bullet.vy = bullet.uncertaintyX = 0;
    v[5] = v[11] = 0;
    v[16] = 1;
    Safety pending({0, 0}, motion, 33, 1, 12, lasers);
    const auto center = Safety::Bits(1) << Safety::center;
    assert(!(pending.free[0][32] & center) && v[11] == 0);
    v[12] = 2;
    Safety inactiveBody({0, 0}, motion, 33, 1, 12, lasers);
    assert(inactiveBody.free[0][32] & center);
}

void checkClearance() {
    Safety::Rows mask;
    mask.fill(Safety::range(0, P::side - 1));
    mask[32] ^= Safety::Bits(1) << 64;
    const P::ClearanceRows rows(mask);
    for (int y = 0; y < P::height; ++y)
        for (int x = 0; x < P::side; ++x) {
            if (x == 64 && y == 32)
                continue;
            const int depth = std::min({x, y, P::side - 1 - x, P::height - 1 - y,
                                        std::max(std::abs(x - 64), std::abs(y - 32)) - 1});
            assert(rows.cost(x, y) == P::edgeCost(depth));
        }
    assert(P::edgeCost(0) == 5000 && P::edgeCost(5) == 35 && P::edgeCost(10) == 1);
    for (int i = 1; i <= P::clearance; ++i)
        assert(P::edgeCost(i - 1) >= P::edgeCost(i));
}

// 保持可站掩码完全相同，只通过像素分改变有效缝宽。
// 第一条缝连续占两格。第二条缝位于其后，两者之间有一格正常区域。
template <int axis> void checkGaps(int sign) {
    P::Plane q{}, impulse{}, result{};
    P::Edges e{};
    const int origin = P::index(30, 30);
    auto at = [&](int k) { return origin + sign * axis * k; };
    for (int y = 0; y < P::height; ++y)
        for (int x = 0; x < P::side; ++x) {
            int k = sign * ((axis == 1 ? x : y) - 30);
            q[P::index(x, y)] = k == 1 || k == 2 ? 4 : k == 4 ? 2 : 16;
        }
    P::exits<axis>(q, e);
    auto factor = [](int score) { return (P::one * P::span * score + P::gate / 2) / P::gate; };
    const int first = factor(4), second = factor(2);
    const int both = (first * second + P::one / 2) / P::one;
    assert(first < P::one && both < first && both > 0);
    for (int k = 0; k <= P::radius; ++k) {
        impulse.fill(0);
        impulse[at(k)] = P::one;
        P::spread<axis, false>(impulse, e, result);
        assert(result[origin] == (k < 3 ? P::one : k < 5 ? first : both));
    }
    // 真正的墙阻断传播，不能跨过去借另一边的安全分。
    q[at(3)] = 0;
    P::exits<axis>(q, e);
    P::spread<axis, false>(impulse, e, result);
    assert(result[origin] == 0);
}

void checkReplayStyle() {
    using namespace refuge;
    assert(P::positionCost(0) == 0 && P::positionCost(P::positionScale) == 2);
    for (int x = 1; x <= 184; ++x) {
        assert(P::positionCost(x) == P::positionCost(-x));
        assert(P::positionCost(x) >= P::positionCost(x - 1));
    }
    const P::Input slow{1, 0, true}, fast{1, 0, false}, stop{};
    assert(P::toll(stop) == 0 && P::toll(slow) == 0 && P::toll({1, 1, true}) == 0);
    assert(P::toll(fast) == 7 && P::toll({1, 1, false}) == 7);
    const P::Input reverse{-1, 0, true}, up{0, 1, true};
    assert(P::turn(slow, slow, 1) == 0);
    assert(P::turn(slow, up, 4) < P::turn(slow, reverse, 4));
    assert(P::turn(slow, up, 1) > P::turn(slow, up, 4));
    assert(P::turn(slow, fast, 4) > P::turn(slow, stop, 4));

    struct Hint { double age, start, active, x, y, length, angle, rotationLeft, width; };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    // 窗口跨越第 64 位。空场静止时不为延长按键而起步。
    assert(Safety::range(62, 66) == (Safety::Bits(31) << 62));
    assert(Safety::range(126, 130) == (Safety::Bits(31) << 126));
    assert(Safety::range(P::side - 1, P::side + 7) == (Safety::Bits(1) << (P::side - 1)));
    Point hold{0, P::preferredY};
    Safety calm(hold, motion, 33, 1, P::delay, lasers);
    P rest;
    rest.choose(calm, hold);
    for (auto key : rest.pending)
        assert(!key.x && !key.y);

    // 同一帧左右两格均可站。即将被占用的像素成本应提高，但不能被标为当前不可站。
    calm.free[2][32] &= ~(Safety::Bits(1) << (Safety::center + 12));
    rest.score(calm);
    auto a = rest.values[0][P::index(Safety::center + 12, 32)];
    auto b = rest.values[0][P::index(Safety::center - 12, 32)];
    assert(b < a && a < P::wall);

    for (int sign : {-1, 1}) {
        Point start{sign * 130., P::preferredY};
        Safety field(start, motion, 33, 1, P::delay, lasers);
        P open;
        open.choose(field, start);
        Point p = start;
        for (auto key : open.pending)
            p = P::advance(p, key);
        assert(std::abs(p.x) < std::abs(start.x));

        // 只留朝外的一步。回中偏好不能覆盖不可站像素。
        field.free[0].fill(0);
        field.free[0][32] = Safety::Bits(1) << (Safety::center + sign * 2);
        P narrow;
        narrow.choose(field, start);
        auto key = narrow.pending.front();
        assert(key.x == sign && !key.y && key.focus);
    }
}

void checkField() {
    using namespace refuge;
    struct Hint { double age, start, active, x, y, length, angle, rotationLeft, width; };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    Point center{0, -100};
    LocalSafety near(center, motion, 33, 1, P::delay, lasers);
    FieldSafety clear({0, 0}, motion, 33, 1, P::delay, lasers);
    P plan;
    plan.scoreField(clear);
    plan.score(near);
    int outside = P::index(P::side + 4, 32);
    int edge = P::index(P::side - 1, 32);
    assert(plan.values[0][outside] < P::wall);
    int before = plan.values[0][edge];
    // 仅在精细窗口之外放一堵墙，验证全屏信息能影响内部落点。
    auto &v = motion[0].row.v;
    v[3] = 2;
    v[4] = 80;
    v[5] = -100;
    v[6] = 5;
    v[7] = 60;
    v[11] = 1;
    LocalSafety same(center, motion, 33, 1, P::delay, lasers);
    FieldSafety blocked({0, 0}, motion, 33, 1, P::delay, lasers);
    assert(same.free == near.free);
    plan.scoreField(blocked);
    plan.score(same);
    assert(plan.values[0][outside] == P::wall);
    assert(plan.values[0][edge] > before && plan.values[0][edge] < P::wall);
    assert(plan.field[0][P::fieldIndex(80, -100)] == P::wall);
    assert(plan.field[0][P::fieldIndex(-80, -100)] < P::wall);
    unsigned hash = 0;
    for (auto &frame : plan.field)
        for (int value : frame)
            hash = hash * 31u + value;
    std::printf("%08x ", hash);
}

void checkClosing() {
    using A = P::Apertures;
    const P::Slot small{124, 134, 26, 15};
    const P::Slot closing{126, 132, 17, 7};
    const int rate = A::rate(small, {closing});
    assert(rate > 0 && rate > A::rate(small, {{125, 133, 17, 11}}));
    assert(!A::rate(closing, {small}));
    assert(!A::rate(small, {{125, 135, 17, 9}})); // 平移且像素分变化
    assert(!A::rate(small, {{126, 132, 17, 16}})); // 有效宽度没有缩小
    assert(!A::rate(small, {{110, 116, 17, 7}})); // 别的缝
    assert(!A::rate(small, {}));
    assert(!A::rate(small, {closing, {124, 134, 16, 15}}));
    for (int width : {P::tiny, P::tiny + 1, P::gate, 10 * P::pixel})
        assert(!A::rate({124, 134, 26, width}, {closing}));
    P::Plane q{};
    Safety::Rows mask{};
    for (int j = 0; j < 11; ++j) {
        mask[26] = mask[26] | (Safety::Bits(1) << (124 + j));
        mask[18 + j] = mask[18 + j] | (Safety::Bits(1) << 4);
        q[P::index(124 + j, 26)] = q[P::index(4, 18 + j)] = j < 4 ? 2 : 1;
    }
    mask[8] = Safety::range(0, 3) | Safety::range(P::side - 3, P::side - 1);
    for (int j : {0, 1, 2, 3, P::side - 1, P::side - 2, P::side - 3})
        q[P::index(j, 8)] = 1;
    A slots;
    slots.collect(mask, q);
    assert(slots.rows.size() == 12 && slots.cols.size() == 19);
    auto contains = [](const std::vector<P::Slot> &items, int lo, int hi, int line) {
        for (auto &s : items)
            if (s.lo == lo && s.hi == hi && s.line == line && s.width == 15)
                return true;
        return false;
    };
    assert(contains(slots.rows, 124, 134, 26));
    assert(contains(slots.cols, 18, 28, 4));
    P::Grid grid{};
    A::apply<1>(grid, {small}, {closing});
    for (int j = 0; j < P::side; ++j)
        assert(grid[P::index(j, 26)] == (j >= 124 && j <= 134 ? rate * P::pixel : 0));
    assert(!grid[P::index(130, 25)] && !grid[P::index(130, 27)]);
    P::Way way;
    way.update({0, 1});
    way.update({1, 1});
    way.update({1, 0});
    assert(!way.change({1, 0}));
    assert(way.change({0, -1}) > way.change({0, 1}));
    way.update({});
    assert(way.change({0, -1}) > way.change({0, 1}));
    for (int j = 0; j < 5; ++j)
        way.update({});
    assert(!way.change({0, -1}));
}

// 回推整行的向量结果必须等于逐个落点结算的结果，尤其是墙和接近饱和的代价。
void checkPropagation() {
    P solver;
    P::Grid grid;
    // 与实际评分一致，先把整行写入网格，避免 MinGW 8 在栈上暂存 32 字节向量。
    auto batch = std::make_unique<P::Grid>();
    std::mt19937 random(59);
    for (int d = 0; d <= 8; ++d) {
        solver.fast = d;
        solver.slow = d / 2;
        solver.fd = d * 7 / 10;
        solver.sd = d * 7 / 20;
        for (auto &v : grid)
            v = random() % 4 ? int16_t(random() % 27501) : P::wall;
        for (int y = 0; y < P::height; ++y)
            for (int x = 0; x < P::side; x += P::lanes) {
                int i = P::index(x, y);
                *reinterpret_cast<P::Lane *>(batch->data() + i) = solver.futureRow(grid.data() + i);
            }
        for (int y = 0; y < P::height; ++y)
            for (int x = 0; x < P::side; ++x) {
                int i = P::index(x, y);
                assert((*batch)[i] == solver.futureCost(grid.data() + i));
            }
    }
}

int main() {
    checkForecast();
    checkClearance();
    checkReplayStyle();
    checkClosing();
    checkField();
    checkPropagation();
    for (int sign : {-1, 1}) {
        checkGaps<1>(sign);
        checkGaps<P::stride>(sign);
    }
    P::PixelRoom room;
    const auto curve = P::makeCurve();
    std::mt19937 engine(13);
    unsigned hash = 0;
    for (int trial = 0; trial < 100; ++trial) {
        P::Grid g{};
        g.fill(P::wall);
        for (int y = 0; y < P::height; ++y)
            for (int x = 0; x < P::side; ++x)
                if (!trial || engine() % 9)
                    g[P::index(x, y)] = trial ? engine() % 300 : 0;
        auto before = g;
        room.update(g, curve);
        if (!trial)
            assert(room.mass[P::index(32, 32)] == P::full);
        for (int y = 0; y < P::height; ++y)
            for (int x = 0; x < P::side; ++x) {
                int i = P::index(x, y);
                assert(room.mass[i] <= P::full);
                assert((before[i] == P::wall) == (g[i] == P::wall));
                hash = hash * 31u + room.mass[i];
            }
    }
    std::printf("%08x\n", hash);
}

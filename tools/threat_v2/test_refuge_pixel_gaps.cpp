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

void checkObservedRestart() {
    using namespace refuge;
    Row r{};
    r.v[3]=2;r.v[6]=r.v[7]=2;r.v[11]=r.v[16]=1;
    auto predict=[&](const RestartHistory &history,Point self) {
        Row seen=r;
        seen.v[15]=-.3;
        auto arc=ObservedArc::fit({0,-.5},{0,-.4},{0,-.3});
        history.apply(seen,arc,self);
        return arc;
    };
    RestartHistory history;
    r.v[15]=-1;
    for(int i=1;i<=2;++i)history.observe(r,{0,-.2},{0,-.1},i,{20,0});
    auto before=predict(history,{20,0});
    assert(!before.restartAt);
    history.observe(r,{0,-.2},{0,-.1},3,{20,0});
    auto after=predict(history,{20,0});
    assert(!before.restartAt && after.restartAt==3);
    assert(std::abs(after.displacement(0,-.3,5).y+3.3)<1e-6);
    r.v[15]=-2;
    history.observe(r,{0,-.2},{0,-.1},4,{20,0});
    assert(!predict(history,{20,0}).restartAt);
    // 重启前改变自机位置，预测只使用新的当前坐标。
    RestartHistory aimed;
    r.v[4]=6;r.v[14]=6;r.v[15]=0;
    for(int i=1;i<=3;++i)aimed.observe(r,{0,-.2},{0,-.1},i,{30,0});
    auto turn=predict(aimed,{-24,-.3});
    assert(turn.restartAt==3 && std::abs(turn.displacement(0,-.3,4).x+12)<1e-6);
}

void checkTimedEmitter() {
    using namespace refuge;
    Row r{};
    r.v[3]=11;r.v[5]=-15;r.v[6]=15;r.v[7]=4;r.v[8]=90;
    r.v[12]=3;r.v[14]=15;r.v[15]=15;r.v[16]=4;r.v[17]=13;r.v[19]=8;
    auto m=observedMotion(r,nullptr,0);
    Frame f;
    f.add(r,29);
    assert(f.shapes.empty() && !extrapolateObserved(m,3).v[11]);
    auto on=extrapolateObserved(m,4),longer=extrapolateObserved(m,5);
    assert(on.v[11]==1 && on.v[5]==0 && on.v[6]==15);
    assert(longer.v[5]==15 && longer.v[6]==30 && !extrapolateObserved(m,8).v[11]);
    std::unordered_map<int,Driver::PhaseLaserHint> lasers;
    std::unordered_map<int64_t,Moving> motion{{0,m}};
    LocalSafety area({0,0},motion,29,1,0,lasers);
    auto bit=LocalSafety::Bits(1)<<LocalSafety::center;
    assert(area.free[2][32]&bit);
    assert(!(area.free[3][32]&bit) && (area.free[3][56]&bit));
    assert(!(area.free[4][56]&bit) && (area.free[7][32]&bit));
}

// 恢复当帧已经沿原方向移动。停判中仍看得见横移，但实测碰撞和两种网格都必须留空。
void checkBulletPause() {
    using namespace refuge;
    Row r{};
    r.v[3]=2;r.v[6]=r.v[7]=2;r.v[11]=1;
    r.v[16]=1;r.v[17]=20;r.v[18]=2;r.v[19]=5;
    assert(Shape(r).row.v[17]==4);
    struct Hint { double age, start, active, x, y, length, angle, rotationLeft, width; };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t,Moving> motion;
    motion[0]=observedMotion(r,nullptr,0);
    auto check=[&](const auto &area) {
        using Grid=std::decay_t<decltype(area)>;
        auto center=typename Grid::Bits(1)<<Grid::center;
        for(int j=0;j<6;++j)
            assert(bool(area.free[j][Grid::height/2]&center)==motion[0].paused(j+1));
    };
    check(LocalSafety({0,0},motion,29,1,0,lasers));
    check(FieldSafety({0,0},motion,29,1,0,lasers));
    assert(extrapolateObserved(motion[0],1).v[11]==1);
    assert(extrapolateObserved(motion[0],2).v[11]==0);
    assert(extrapolateObserved(motion[0],5).v[11]==1);
    r.v[4]=-1;r.v[5]=2;r.v[11]=0;r.v[15]=-2;
    r.v[16]=2;r.v[18]=0;r.v[19]=3;
    Row prev=r;prev.v[4]=-1.5;
    Frame actual;
    actual.add(r,29);
    assert(actual.shapes.empty());
    auto &m=motion[0];
    m=observedMotion(r,&prev,1);
    auto wake=extrapolateObserved(m,3);
    assert(!extrapolateObserved(m,2).v[11] && wake.v[11]==1);
    assert(wake.v[4]==0 && wake.v[5]==0 && wake.v[17]==4);
    assert(extrapolateObserved(m,4).v[5]==-2);
    LocalSafety area({0,0},motion,29,1,0,lasers);
    auto bit=LocalSafety::Bits(1)<<LocalSafety::center;
    assert(area.free[1][32]&bit);
    assert(!(area.free[2][32]&bit));
    // 已知同向漂移。从停判前一帧到恢复帧，100 次漂移与一次正常位移。
    r.v[4]=0;r.v[5]=32;r.v[11]=1;
    r.v[16]=-.3;r.v[18]=1;r.v[19]=101;
    m=observedMotion(r,nullptr,0);
    auto hidden=extrapolateObserved(m,80);
    assert(!hidden.v[11] && std::abs(hidden.v[5]-8)<1e-9);
    assert(std::abs(extrapolateObserved(m,101).v[5])<1e-9);
    // 重新显形时没有相邻帧也能正确恢复，安全区与实际判定同步。
    r.v[11]=0;r.v[5]=2.6;r.v[18]=0;r.v[19]=3;
    m=observedMotion(r,nullptr,0);
    assert(std::abs(extrapolateObserved(m,3).v[5])<1e-9);
    assert(std::abs(extrapolateObserved(m,4).v[5]+2)<1e-9);
    LocalSafety resumed({0,0},motion,29,1,0,lasers);
    assert(resumed.free[1][32]&bit);
    assert(!(resumed.free[2][32]&bit));
}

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
    // 已知在观测后第14帧激活，输入延迟12帧。物体和光柱均不能提早封路。
    for (int type : {2, 3, 4, 11}) {
        v[3] = type;
        v[4] = type == 2 || type == 11 ? 0 : -10;
        v[6] = type == 2 || type == 11 ? 2 : type == 3 ? 0 : 10;
        v[7] = type == 2 ? 2 : type == 3 ? 20 : 0;
        v[12] = 3;
        v[14] = type == 4 ? 2 : 0;
        v[15] = 4;
        v[16] = 14;
        v[17] = type == 3 ? 1 : 3;
        Safety warning({0, 0}, motion, 33, 1, 12, lasers);
        assert(warning.free[0][32] & center);
        assert(!(warning.free[1][32] & center));
        Frame actual;
        actual.add(bullet.row, 33);
        assert(actual.shapes.empty());
        if (type == 3) {
            v[17] = 2;
            Safety unknown({0, 0}, motion, 33, 1, 12, lasers);
            assert(unknown.free[0][32] & center);
            assert(!(unknown.reliable[0][32] & center));
            v[11] = 1;
            v[12] = 1;
            Safety active({0, 0}, motion, 33, 1, 12, lasers);
            assert(!(active.free[0][32] & center));
            v[11] = 0;
        }
    }
    // 只知道创建时间时，允许经过；预计到期后降低该位置的可靠性。
    {
        Moving cue{};
        auto &r=cue.row.v;
        r[3]=0; r[6]=8; r[12]=3; r[16]=14; r[17]=4;
        Safety birth({0,0}, {{1,cue}}, 33, 1, 12, lasers);
        assert(birth.reliable[0][32]&center);
        assert(!(birth.reliable[1][32]&center));
        assert(birth.free[1][32]&center);
        assert(birth.lineClear.empty());
        Moving line = cue;
        auto &v = line.row.v;
        v[3] = 3;
        v[4] = -80;
        v[6] = 0;
        v[7] = 160;
        v[15] = 8;
        Safety lit({0,0}, {{1,line}}, 33, 1, 12, lasers);
        assert(lit.free[1][32] & center);
        assert(lit.room[0][32] & center);
        assert(!(lit.room[1][32] & center));
        assert(P::steadyMask(lit, 0)[32] & center);
        assert(!(P::steadyMask(lit, 1)[32] & center));
        assert(P::steadyMask(lit, 1)[48] & center);
        r[16]=1; r[14]=7;
        assert(observedMotion(cue.row,nullptr,0).vx==0);
        r[12]=0;
        auto prior=cue.row;
        prior.v[4]=10;
        assert(observedMotion(cue.row,&prior,1).vx==7);
        r[16]=0;
        assert(observedMotion(cue.row,&prior,1).vx==-10);
        assert(observedMotion(cue.row,&prior,2).vx==0);
    }
    // 倒计时以观测为零点。第 14 帧亮起，16 帧两侧释放，18 帧中点也可站。
    {
        Row signal{};
        auto &v=signal.v;
        v[2]=201; v[3]=3; v[4]=-60; v[7]=120; v[12]=3;
        v[15]=8; v[16]=14; v[17]=9; v[18]=16; v[19]=18;
        auto timed=observedMotion(signal,nullptr,0);
        assert(timed.row.v[17]==1 && timed.fullUntil==16 && timed.until==18);
        Safety grid({0,0},{{1,timed}},33,1,12,lasers);
        auto side=center << 30;
        assert(grid.free[0][32]&center);
        assert(!(grid.free[1][32]&side) && !(grid.free[2][32]&center));
        assert((grid.free[3][32]&side) && !(grid.free[3][32]&center));
        assert(!(grid.free[4][32]&center) && (grid.free[5][32]&center));
        assert(grid.room[5][32]&center);
        assert(!timed.expired(17) && timed.expired(18));
        // 旧格式的末两列是坐标，不能冒充时间。当前真实判定仍须保留。
        v[11]=1; v[12]=1; v[17]=0;
        auto old=observedMotion(signal,nullptr,0);
        assert(!old.expired(30));
        v[17]=8; v[18]=v[19]=1;
        auto ending=observedMotion(signal,nullptr,0);
        assert(ending.expired(1));
        Frame now;
        now.add(signal,33);
        assert(now.shapes.size()==1 && now.shapes.front().hit(0,0));
        Safety released({0,0},{{1,ending}},33,1,12,lasers);
        assert(released.free[0][32]&center);
    }
    // 直线激光在第 13 帧延伸到 x=6。安全区不能漏算伸长，也不能叠加两次。
    {
        Row prev{};
        prev.v[3]=3; prev.v[4]=-60; prev.v[7]=10;
        prev.v[11]=prev.v[12]=1; prev.v[15]=4;
        Row now=prev;
        now.v[7]+=4;
        auto m=observedMotion(now,&prev,1);
        assert(m.growth==4 && extrapolateObserved(m,13).v[7]==66);
        assert(extrapolateObserved(m,60).v[7]==110);
        Safety grid({0,0},{{1,m}},33,1,12,lasers);
        assert(!(grid.free[0][32]&center) && (grid.free[0][32]&(center<<24)));
        m.fullUntil=15; m.until=20;
        assert(extrapolateObserved(m,15).v[7]==4 && m.expired(20));
        assert(!observedMotion(now,&prev,2).growth);
        prev.v[11]=0;
        assert(!observedMotion(now,&prev,1).growth);
    }
    // 变宽光束从高处向下伸展。只移动光头也会改变 13 帧后的安全区。
    {
        Row prev{};
        auto &p = prev.v;
        p[3] = 12;
        p[5] = 190;
        p[6] = 30;
        p[8] = -90;
        p[11] = p[12] = 1;
        p[14] = 80;
        p[15] = p[16] = 7.5;
        Row now = prev;
        now.v[14] += 10;
        auto beam = observedMotion(now, &prev, 1);
        assert(beam.growth == 10 && !Shape(now).hit(0, 0));
        assert(Shape(extrapolateObserved(beam, 13)).hit(0, 0));
        assert(extrapolateObserved(beam, 48).v[7] == 240);
        Safety forecast({0,0}, {{1,beam}}, 41, 1, 12, lasers);
        assert(!(forecast.free[0][32] & center));
        assert(observedMotion(now, nullptr, 0).growth == 0);
        assert(observedMotion(now, &prev, 2).growth == 0);
        now.v[7] += 10;
        now.v[14] -= 20;
        assert(observedMotion(now, &prev, 1).growth == 0);
    }
    // 光源每帧右移 1，光轴每帧转 1°。矩形中心的圆弧位移不能重复算作平移。
    {
        Row prev{};
        prev.v[3] = 11;
        prev.v[12] = 1;
        prev.v[4] = prev.v[6] = 295;
        prev.v[7] = 120;
        Row now = prev;
        now.v[4] = 1 + 295 * std::cos(pi / 180);
        now.v[5] = 295 * std::sin(pi / 180);
        now.v[8] = 1;
        auto end = extrapolateObserved(observedMotion(now, &prev, 1), 89);
        assert(std::abs(end.v[4] - 90) < 1e-7 && std::abs(end.v[5] - 295) < 1e-7);
    }
    // 未定时的椭圆提示使用角度，不得把提示类型 2 当成实际椭圆的方向余弦开关。
    {
        Row oval{};
        oval.v[3] = 1;
        oval.v[6] = 8;
        oval.v[7] = 4;
        oval.v[12] = 3;
        oval.v[17] = 2;
        Shape shape(extrapolateObserved(observedMotion(oval, nullptr, 0), 1));
        assert(std::abs(shape.x0 + 8) < 1e-5 && std::abs(shape.y1 - 4) < 1e-5);
    }
    // 同一束光的中央短段和全长按不同倒计时投影。第 13 帧仍可站，
    // 第 14 帧只封中点，直到第 20 帧才封住两侧。
    motion.clear();
    auto warn = [&](int part, int length, int wait) {
        auto &r = motion[65536 + part].row.v;
        r[1] = 1;
        r[2] = part;
        r[3] = 3;
        r[4] = -length / 2;
        r[7] = length;
        r[12] = 3;
        r[15] = 10;
        r[16] = wait;
        r[17] = 1;
    };
    warn(201, 100, 20);
    warn(203, 10, 14);
    Safety beam({0, 0}, motion, 30, 1, 12, lasers);
    const auto sides = (center << 26) | (center >> 26);
    assert(beam.free[0][32] & center);
    for (int j = 1; j < 7; ++j) {
        assert(!(beam.free[j][32] & center));
        assert((beam.free[j][32] & sides) == sides);
    }
    assert(!(beam.free[7][32] & (center | sides)));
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

void checkCaptureMode() {
    using namespace refuge;
    refuge_reset(30);
    assert(playerMotion.top == 208); // 独立原版后端
    refuge_configure_capture(0,192);
    assert(!driver.localPlanner.aimEnabled && playerMotion.top == 192);
    assert(!inside({0,193}) && playerMotion.step({0,191},0,1,false).y == 192);
    assert(P::heightCost(-208) == 0 && P::heightCost(-144) == 0);
    assert(P::heightCost(-138) == 1 && P::heightCost(0) == 24);
    // 横向通道受限时，允许先向上避让，仍对长时间停留在高位计费。
    auto &idle = driver.localPlanner;
    idle.constrained = 1;
    assert(idle.rowCost(0) - idle.rowCost(-144) == 24);
    idle.constrained = 0;
    std::unordered_map<int, Driver::PhaseLaserHint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    auto &r = motion[1].row.v;
    r[4] = 120; r[5] = 96; r[6] = 16; r[11] = 1; r[12] = 5; r[17] = 1;
    Point pos{0, -176};
    assert(P::observedAim(motion,pos).active);
    // 不开枪时，提供侧面的有效受弹目标必须与没有目标时得到相同输入。
    auto empty=std::make_unique<P>();
    Point control=pos;
    for (int t=0;t<P::delay+P::refresh;++t) {
        pos=idle.step(pos,motion,30,1,lasers);
        control=empty->step(control,{},30,1,lasers);
        assert(pos.x==control.x && pos.y==control.y);
    }
    assert(pos.x==0 && pos.y==-176 && !idle.aim.active && idle.aimedUpdates==0);
    auto grid=std::make_unique<Safety>(Point{0,192},motion,30,1,P::delay,lasers);
    assert(grid->standable(0)[32] && !grid->standable(0)[33]);
    refuge_reset(30);
    refuge_configure_capture(1,192);
    driver.localPlanner.step(pos,motion,30,1,lasers);
    assert(driver.localPlanner.aimedUpdates==1);
    refuge_reset(33);
}

void checkReplayStyle() {
    using namespace refuge;
    P inactive;
    for (int x = 0; x <= 184 - P::borderWidth; ++x)
        assert(!inactive.lateralCost(x) && !inactive.lateralCost(-x));
    assert(inactive.lateralCost(184) == P::borderCap && inactive.lateralCost(-184) == P::borderCap);
    assert(P::verticalCost(-208) == P::borderCap && P::verticalCost(playerMotion.top) == P::borderCap);
    assert(!P::verticalCost(-200) && !P::verticalCost(0));
    const P::Input slow{1, 0, true}, fast{1, 0, false}, stop{};
    assert(P::toll(stop) == 0 && P::toll(slow) > 0 && P::toll(slow) == P::toll({1, 1, true}));
    assert(P::toll(fast) > P::toll(slow) && P::toll(fast) == P::toll({1, 1, false}));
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
    Point hold{0, -182};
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
        Point start{sign * 130., -182};
        Safety field(start, motion, 33, 1, P::delay, lasers);
        P open;
        open.choose(field, start);
        for (auto key : open.pending)
            assert(!key.x && !key.y);

        // 击破目标在侧面时应向外对位。耐久、临时关闭受弹或目标消失时均不追。
        auto &r = motion[1].row.v;
        r[4] = sign * 130.;
        r[5] = 100;
        r[6] = 24;
        r[11] = 1;
        r[12] = 5;
        assert(!P::observedAim(motion, hold).active);
        r[17] = 1;
        P attack;
        attack.aim = P::observedAim(motion, hold);
        assert(attack.aim.active && !attack.aim.cost(sign * 110.) && attack.aim.cost(0) > 0);
        assert(attack.lateralCost(sign * 184.) == attack.aim.cost(sign * 184.) + P::borderCap);
        // 走完整的全屏和近处两级评分，检查延迟后实际执行的输入。
        Point aligned = hold;
        for (int t = 0; t < P::delay + P::refresh; ++t) {
            aligned = attack.step(aligned, motion, 33, 1, lasers);
            if (t < P::delay)
                assert(aligned.x == hold.x && aligned.y == hold.y);
        }
        assert(sign * aligned.x > 0 && attack.aimedUpdates == 2);
        r[11] = 0;
        assert(!P::observedAim(motion, hold).active);
        motion.clear();
        assert(!P::observedAim(motion, hold).active);
        for (int t = 0; t < P::refresh; ++t)
            aligned = attack.step(aligned, motion, 33, 1, lasers);
        assert(!attack.aim.active && attack.aimedUpdates == 2);

        // 空场板边不按贴弹收费，但外侧仍是墙。紧邻板边的真弹不能被抹掉。
        Point edge{sign * 184., -160};
        auto atEdge = std::make_unique<Safety>(edge, motion, 33, 1, P::delay, lasers);
        const int x = Safety::center;
        assert(!(atEdge->standable(0)[32] & (Safety::Bits(1) << (x + sign))));
        assert(P::ClearanceRows(atEdge->free[0]).cost(x, 32) == P::edgeCost(9));
        atEdge->free[0][32] &= ~(Safety::Bits(1) << (x - sign));
        assert(P::ClearanceRows(atEdge->free[0]).cost(x, 32) == P::edgeCost(0));
        auto &bullet = motion[2].row.v;
        bullet[3] = 2;
        bullet[4] = edge.x + sign * 6;
        bullet[5] = edge.y;
        bullet[6] = bullet[7] = 2;
        bullet[11] = 1;
        auto outside = std::make_unique<Safety>(edge, motion, 33, 1, P::delay, lasers);
        assert(outside->standable(0)[32] & (Safety::Bits(1) << x));
        assert(P::ClearanceRows(outside->free[0]).cost(x, 32) == P::edgeCost(2));
        motion.clear();

        // 只留朝外的一步。输出偏好不能覆盖不可站像素。
        field.free[0].fill(0);
        field.free[0][32] = Safety::Bits(1) << (Safety::center + sign * 2);
        P narrow;
        narrow.aim = {true, 0, 24};
        narrow.choose(field, start);
        auto key = narrow.pending.front();
        assert(key.x == sign && !key.y && key.focus);
    }
}

// 同一方向误差在本轮末帧仍为硬约束。下一帧才允许把过远的投影改为软费用。
template <class Grid>
void checkDistant() {
    using namespace refuge;
    struct Hint { double age, start, active, x, y, length, angle, rotationLeft, width; };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    Moving &m = motion[0];
    auto &r = m.row.v;
    r[3] = 2;
    r[6] = r[7] = 2;
    r[11] = 1;
    m.vy = -8;
    m.uncertaintyX = directionPerceptionSpread({0, m.vy}).x;
    // 方向误差每次更新增加超过一格，但总误差尚不足三格，仍须保住本轮最后一步。
    Moving test = m;
    test.uncertaintyX = .08;
    assert(test.uncertaintyX * (P::delay + P::refresh + 1) < Grid::spreadLimit);
    assert(!Grid::uncertain(test, P::refresh - 1, P::delay));
    assert(Grid::uncertain(test, P::refresh, P::delay));
    test.uncertaintyX = .06;
    assert(!Grid::uncertain(test, P::refresh, P::delay));
    assert(Grid::uncertain(test, P::horizon - 1, P::delay));
    const auto center = typename Grid::Bits(1) << Grid::center;
    const int y = Grid::height / 2;
    r[5] = -m.vy * (P::delay + P::refresh);
    Grid near({0, 0}, motion, 33, 1, P::delay, lasers);
    assert(!(near.free[P::refresh - 1][y] & center));
    r[5] -= m.vy;
    Grid far({0, 0}, motion, 33, 1, P::delay, lasers);
    assert(far.free[P::refresh][y] & center);
    assert(!(far.reliable[P::refresh][y] & center));
    // 两个连续位移一致后，远期弹体仍封路，但方向误差最外圈只影响可信度。
    m.steadyVelocity = true;
    Grid straight({0, 0}, motion, 33, 1, P::delay, lasers);
    assert(!(straight.free[P::refresh][y] & center));
    const auto fringe = center << (Grid::pitch == 1 ? 6 : 2);
    assert(straight.free[P::refresh][y] & fringe);
    assert(!(straight.reliable[P::refresh][y] & fringe));
    m.steadyVelocity = false;
    // 另一颗确定的弹仍封住这个像素，不能被软费用覆盖。
    motion[1] = m;
    motion[1].vy = motion[1].uncertaintyX = motion[1].row.v[5] = 0;
    Grid blocked({0, 0}, motion, 33, 1, P::delay, lasers);
    assert(!(blocked.free[P::refresh][y] & center));
}

// 两列等速弹之间可以沿缝低速微调，但不应横穿弹列去找另一条缝。
void checkHold() {
    using namespace refuge;
    struct Hint { double age, start, active, x, y, length, angle, rotationLeft, width; };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    Point start{0, -182};
    for (int i = 0; i < 8; ++i)
        for (int sign : {-1, 1}) {
            Moving &m = motion[10 * sign + i];
            auto &r = m.row.v;
            r[3] = 2;
            r[4] = sign * 8;
            r[5] = start.y + 4.5 * (P::delay + 1 + 4 * i);
            r[6] = r[7] = 2;
            r[11] = 1;
            m.vy = -4.5;
            m.uncertaintyX = directionPerceptionSpread({0, m.vy}).x;
        }
    Safety area(start, motion, 33, 1, P::delay, lasers);
    const auto center = Safety::Bits(1) << Safety::center;
    const int y = P::height / 2;
    assert(P::holdMask(area, 0)[y] & center);
    P planner;
    planner.step(start, motion, 33, 1, lasers);
    int steps = 0;
    for (auto key : planner.pending) {
        assert(!key.x && key.focus);
        steps += std::abs(key.y);
    }
    assert(steps <= 2);
    area.room[P::holdRadius][y] &= ~center;
    assert(!(P::holdMask(area, 0)[y] & center));
    assert(area.free[0][y] & center);
}

// 只有宽区或只有窄区时，跳过衰减乘法仍须正确处理边界和中间的墙。
void checkUniformWidths() {
    P::Plane q{}, expected{}, actual{};
    P::Edges x{}, y{};
    for (int value : {1, P::pixel}) {
        for (int row = 0; row < P::height; ++row)
            for (int col = 0; col < P::side; ++col)
                q[P::index(col, row)] = col == 63 || row == 25 ? 0 : value;
        assert(!P::exits<1>(q, x));
        assert(!P::exits<P::stride>(q, y));
        P::spread<1, false>(q, x, expected);
        P::spread<1, false, false>(q, x, actual);
        assert(expected == actual);
        P::spread<P::stride, true>(q, y, expected);
        P::spread<P::stride, true, false>(q, y, actual);
        assert(expected == actual);
    }
}

// 远期允许的时机误差更大。精细格和全屏格都限于同一次观测，首尾不越界。
template <class Grid>
void checkTiming() {
    using namespace refuge;
    struct Hint { double age, start, active, x, y, length, angle, rotationLeft, width; };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    Grid area({0, 0}, motion, 33, 1, P::delay, lasers);
    const auto center = typename Grid::Bits(1) << Grid::center;
    const int y = Grid::height / 2;
    assert(P::timingRadius(0) == 3 && P::timingRadius(P::horizon - 1) == 7);
    for (int t = 0; t < P::horizon; ++t) {
        if (t)
            assert(P::timingRadius(t) >= P::timingRadius(t - 1));
        for (int sign : {-1, 1})
            for (int d : {P::timingRadius(t), P::timingRadius(t) + 1}) {
                int j = t + sign * d;
                if (j < 0 || j >= P::horizon)
                    continue;
                auto before = area.free[j][y];
                area.free[j][y] &= ~center;
                auto steady = P::steadyMask(area, t);
                assert(bool(steady[y] & center) == (d > P::timingRadius(t)));
                assert(area.free[t][y] & center);
                area.free[j][y] = before;
            }
    }
}

void checkExits() {
    // 同一小片里聚集了超过全局截断数的廉价落点，仍须保留左右两个方向。
    for (int t : {0, 1}) {
        P::Options options{};
        int n = 0;
        auto add = [&](double x, double y, int cost) {
            auto &o = options[n++];
            o.p = {x, y};
            o.estimate = cost;
        };
        for (int k = 0; k < P::keep * 4; ++k)
            add(k % 16, k / 16, k);
        add(-32, 0, 301);
        add(-32, 0, 300);
        add(32, 0, 400);
        P::reserveExits(options, n, {0, 0}, t);
        assert(options[0].reserved && !options[n - 3].reserved);
        assert(options[n - 2].reserved && options[n - 1].reserved);
        assert(options[n - 2].estimate == 300 && options[n - 1].estimate == 400);
    }
    P::Options options{};
    for (int k = 0; k < P::keep; ++k) {
        options[k].p = {double((k - P::keep / 2) * P::groupSize), 0};
        options[k].estimate = P::keep - k;
    }
    P::reserveExits(options, P::keep, {0, 0}, 0);
    for (int k = 0; k < P::keep; ++k)
        assert(options[k].reserved == (k >= P::keep - P::reservedCount));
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

void checkReserve() {
    using namespace refuge;
    using F = FieldSafety;
    struct Hint { double age, start, active, x, y, length, angle, rotationLeft, width; };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    // 跨过第 64 位时，短缝也不能被相邻的横向通道算进去。
    auto wide = F::range(60, 67);
    assert(P::longRuns(wide | F::range(70, 76)) == wide);
    assert(P::longRuns(F::range(0, 8) | F::range(86, 95)) == (F::range(0, 8) | F::range(86, 95)));
    F all({0, 0}, motion, 33, 1, P::delay, lasers);
    P::Tail tail({0, 0}, motion, 33, 1, P::delay, lasers);
    P p;
    p.startY = -176;
    const int mid = P::fieldIndex(0, -176);
    p.scoreReserve(all, tail);
    assert(p.constrained == 0 && p.reserve[mid] == 0);
    assert(p.crossing == 0 && p.softCap == P::timingCap);
    assert(p.rowCost(-176) < p.rowCost(-156));
    for (int x = 0; x <= 184; x += 4)
        assert(p.reserve[P::fieldIndex(-x, -176)] == p.reserve[P::fieldIndex(x, -176)]);

    // 远期封闭只抬高软代价，不能将当前可站位置直接判死。
    auto empty = all.standable(0);
    for (auto &rows : tail.reliable)
        rows.fill(0);
    p.scoreReserve(all, tail);
    assert(p.reserve[mid] > 0 && all.standable(0) == empty);
    tail.reliable = tail.free;
    auto clear = all.free[0];
    all.free[3 * P::surveyPeriod - 1].fill(0);
    p.scoreReserve(all, tail);
    assert(p.constrained == 1 && p.rowCost(-176) == p.rowCost(-156));
    assert(p.crossing == 1 && p.softCap == P::passCap);
    all.free[3 * P::surveyPeriod - 1] = clear;
    p.scoreReserve(all, tail);
    assert(p.constrained < 1 && p.constrained > 0);
    for (int i = 0; i < 8; ++i) {
        all.free[0].fill(0);
        p.scoreReserve(all, tail);
    }
    all.free[0] = clear;
    p.scoreReserve(all, tail);
    assert(p.reserve[mid] > 0 && all.standable(0) == empty);
    for (int i = 0; i < 12; ++i)
        p.scoreReserve(all, tail);
    assert(p.reserve[mid] == 0);

    // 同一物体的稀疏投影必须与逐帧计算的对应帧一致，包括方向误差。
    auto &m = motion[1];
    m.row.v[3] = 2;
    m.row.v[6] = m.row.v[7] = 3;
    m.row.v[11] = 1;
    m.vx = .75;
    m.uncertaintyY = .04;
    P::Tail sparse({0, 0}, motion, 33, 1, P::delay, lasers);
    using Full = SafetyGrid<F::side, F::height, F::pitch, F::Bits, 1, P::surveyCount * P::surveyPeriod>;
    auto dense = std::make_unique<Full>(Point{0, 0}, motion, 33, 1, P::delay, lasers);
    for (int j = 0; j < P::Tail::horizon; ++j) {
        int t = (P::reused + j + 1) * P::surveyPeriod - 1;
        assert(sparse.free[j] == dense->free[t] && sparse.reliable[j] == dense->reliable[t]);
    }
}

void checkPassing() {
    using namespace refuge;
    // 穿排时无需在同一像素等整排弹全部过去，但即将撞上的方向不能因此放行。
    struct Hint { double age, start, active, x, y, length, angle, rotationLeft, width; };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    LocalSafety area({0, -176}, motion, 33, 1, P::delay, lasers);
    int t = 8, y = P::height / 2;
    auto center = LocalSafety::Bits(1) << LocalSafety::center;
    area.free[t + 3][y] &= ~center;
    area.room[t + 3][y] &= ~center;
    assert(!(P::steadyMask(area, t, 0)[y] & center));
    assert(P::steadyMask(area, t, 1)[y] & center);
    assert(!(P::holdMask(area, t)[y] & center));
    assert(!(area.standable(t + 3)[y] & center));
    area.free[t + 1][y] &= ~center;
    assert(!(P::steadyMask(area, t, 1)[y] & center));
    assert(P::timingRadius(0, 1) == 1 && P::timingRadius(P::horizon - 1, 1) == 2);
    for (int sign : {-1, 1}) {
        P::Way w;
        P::Input slow{sign, 0, true}, fast{sign, 0, false}, flip{-sign, 0, false};
        for (int i = 0; i < 6; ++i)
            w.update(slow);
        assert(w.bend(slow) == 0 && w.bend(fast) == 0);
        assert(w.bend(flip) > w.bend({0, 1}) && w.bend({0, 1}) > w.bend({sign, 1}));
        assert(w.inputCost(flip, 1) > w.inputCost(fast, 1));
        assert(w.inputCost(slow, 0) == P::toll(slow));
        for (int i = 0; i < P::directionWindow - 1; ++i)
            w.update({});
        assert(w.bend(flip) > 0);
        w.update({});
        assert(w.bend(flip) == 0);
        for (int i = 0; i < 2 * P::directionWindow; ++i)
            w.update({sign, 1});
        assert(!w.bend({sign, 1}) && w.bend({-sign, -1}) > 0);
    }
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
    assert(way.change({0, -1}) > 0);
    for (int j = 0; j < P::directionWindow; ++j)
        way.update({});
    assert(!way.change({0, -1}));
}

void checkInputHistory() {
    // 从上次已排好的输入重建状态时，持续按住不能凭空多一次起步。
    const P::Input right{1, 0}, left{-1, 0};
    P::Way moving, resting;
    for (int i = 0; i < P::directionWindow; ++i) {
        moving.update(right);
        resting.update({});
    }
    assert(!moving.turns && !resting.turns);
    auto tap = resting;
    tap.update(right);
    for (double through : {0., .5, 1.}) {
        assert(tap.inputCost(right, through) == moving.inputCost(right, through));
        assert(tap.inputCost({}, through) > moving.inputCost({}, through));
    }
    // 一次短按再停六帧已经超出旧的四帧窗口。反向仍比继续走更贵。
    for (int i = 0; i < 6; ++i)
        tap.update({});
    for (double through : {0., .5, 1.}) {
        assert(tap.inputCost(left, through) > tap.inputCost(right, through));
        assert(tap.inputCost(right, through) > resting.inputCost(right, through));
        assert(!tap.inputCost({}, through));
    }
    for (int i = 6; i < P::directionWindow; ++i)
        tap.update({});
    assert(tap.inputCost(left, 0) == resting.inputCost(left, 0));
}

void checkPrecision() {
    using namespace refuge;
    struct Hint { double age, start, active, x, y, length, angle, rotationLeft, width; };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    Safety area({0, -150}, motion, 33, 1, P::delay, lasers);
    const P::PrecisionBounds bounds(area.origin);
    P planner;
    planner.preparePrecision();
    const int x = P::side / 2, y = P::height / 2;
    for (auto &slice : planner.clearanceByTime)
        for (auto &row : slice)
            row.fill(P::clearance - 1);
    for (int sign : {-1, 1}) {
        const P::Input fast{sign, 0, false}, slow{sign, 0, true};
        P::Way w;
        for (int i = 0; i < 6; ++i)
            w.update(fast);
        auto fee = [&](P::Input key) {
            return planner.precisionCost(area, bounds, 0, x, y, w, key);
        };
        assert(!fee(fast) && !fee({}));
        // 经过点及其当帧宽度不变。沿途多个备选停靠点两帧后消失时，应增加移动费用。
        auto &later = planner.clearanceByTime[2][y];
        later[x + 8 * sign] = 2;
        const int one = fee(fast);
        later[x - 8 * sign] = 2;
        assert(one > 0 && fee(fast) > 2 * one);
        later[x + 8 * sign] = later[x - 8 * sign] = P::clearance - 1;

        // 自机正好停在宽处，但按早或按晚两帧可能碰到障碍。低速的同样失误偏移较小。
        for (int side : {-1, 1}) {
            auto &edge = planner.clearanceByTime[3][y][x + side * 9];
            edge = 0;
            assert(fee({}) > 0);
            P::Way careful;
            for (int i = 0; i < 6; ++i)
                careful.update(slow);
            assert(!planner.precisionCost(area, bounds, 0, x, y, careful, {}));
            edge = P::clearance - 1;
        }
        assert(!fee({}));
    }
}

// 回推整行的向量结果必须等于逐个落点结算的结果，尤其是墙和接近饱和的代价。
void checkPropagation() {
    P solver;
    P::Grid grid;
    std::array<uint8_t, P::side> depths;
    for (int i = 0; i < P::side; ++i)
        depths[i] = uint8_t(i % P::clearance);
    for (int i = 0; i < P::side; i += P::lanes)
        *reinterpret_cast<P::Lane *>(grid.data() + i) = P::depthCosts(depths.data() + i);
    for (int i = 0; i < P::side; ++i)
        assert(grid[i] == P::edgeCost(depths[i]));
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

// 逐格重算九个采样点，覆盖小数原点、退化线段、平行边和跨字掩码。
template <class Grid> void checkConvexProjection() {
    using namespace refuge;
    using B = typename Grid::Bits;
    std::mt19937 rng(4100109);
    auto draw = [&](int n) { return int(rng() % (2*n+1))-n; };
    for (int type : {4,9,1,2,11}) for (int t=0; t<180; ++t) {
        Row r{};
        auto &v=r.v;
        v[3]=type;
        v[4]=draw(125); v[5]=draw(120);
        v[6]=draw(220); v[7]=draw(150);
        if (type==4 && t%10==0) { v[6]=v[4]; v[7]=v[5]; }
        if (type<=2) {v[6]=1+std::abs(v[6]);v[7]=1+std::abs(v[7]);}
        v[8]=t%4 ? draw(1800)*.1 : (t/4%4)*90;
        v[14]=type==4 ? draw(60)*.5 : 250+draw(240);
        v[15]=100+draw(100);
        v[16]=t%3 ? .9 : 1.;
        v[17]=t%2 ? 2./3 : 1.;
        Shape s(r);
        Point origin{-Grid::side*Grid::pitch*.5+draw(3)*.25,-Grid::height*Grid::pitch*.5+draw(3)*.25};
        double ex=2.+draw(4)*.5, ey=3.+draw(6)*.5;
        typename Grid::Rows rows;
        rows.fill(Grid::range(0,Grid::side-1));
        Grid::projectConvex(rows,s,origin,ex,ey,0,Grid::side-1,0,Grid::height-1);
        for (int y=0; y<Grid::height; ++y) for (int x=0; x<Grid::side; ++x) {
            bool hit=false;
            for (int u=-1; u<=1; ++u) for (int j=-1; j<=1; ++j)
                hit |= s.hit(origin.x+x*Grid::pitch+ex*u,origin.y+y*Grid::pitch+ey*j);
            assert(bool(rows[y] & (B(1)<<x)) == !hit);
        }
    }
}
// 原有的规划失败计数只统计本批按键中断；完整预测范围另外审计。
void checkContinuation() {
    using namespace refuge;
    playerMotion = PlayerMotion(29);
    const Point start{0, -176};
    std::unordered_map<int, Driver::PhaseLaserHint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    Safety grid(start, motion, 29, 1, P::delay, lasers);
    auto p = std::make_unique<P>();
    int mid = P::index(Safety::center, 32);
    grid.free[20].fill(0);
    p->choose(grid, start);
    assert(p->spanLeft[20][mid] == 0 && p->spanLeft[19][mid] == 1 && p->spanLeft[0][mid] == 20);
    assert(p->shortHorizons == 1 && p->noClearPlan == 0);
    // 左边可站但下一步断路，右边可等到末层。将左边费用直接降到零也不能误选。
    for (int t = 0; t < P::horizon; ++t) {
        grid.free[t].fill(0);
        grid.free[t][32] = Safety::Bits(1) << (Safety::center + 4);
    }
    grid.free[0][32] = grid.free[0][32] | (Safety::Bits(1) << (Safety::center - 4));
    p->pending.clear();
    p->score(grid);
    p->values[0][mid - 4] = 0;
    p->trace(start, grid);
    assert(p->spanLeft[0][mid - 4] == 1 && p->spanLeft[0][mid + 4] == P::horizon);
    assert(p->pending.front().x == 1 && !p->pending.front().focus);
    // 只提交已找到的三步，不用其余十二个默认按键补齐。
    p->pending.clear();
    grid.free[3].fill(0);
    p->choose(grid, start);
    assert(p->pending.size() == 3 && p->noClearPlan == 1);
    assert(p->pending.front().x == 1);
    // 粗网格的断路也必须传进精细窗口外圈。
    FieldSafety field({0, 0}, motion, 29, 1, P::delay, lasers);
    field.free[5].fill(0);
    p->scoreField(field);
    p->score(grid);
    assert(p->fieldSpan[0][P::fieldIndex(80, -176)] == 5);
    assert(p->spanLeft[0][P::index(P::side, 32)] == 5);
    playerMotion = PlayerMotion();
}

void checkRecoveryAndReview() {
    using namespace refuge;
    for (int mode = 0; mode < 4; ++mode) {
        refuge_reset(33);
        Point player{0, 0};
        int first = -1;
        for (int t = 0; t < 60; ++t) {
            Row box{};
            auto &r = box.v;
            r[1] = 22;
            r[3] = 2;
            r[5] = mode == 2 ? 0 : 20 - t;
            r[6] = r[7] = mode == 2 ? 6 : 2;
            r[11] = r[16] = 1;
            r[15] = mode == 2 ? 0 : -1;
            if (mode != 3 && !(mode == 1 && !t))
                driver.observe(&box, 1);
            double out[2];
            driver.step(player.x, player.y, out);
            if (first < 0 && (player.x != out[0] || player.y != out[1]))
                first = t + 1;
            player = {out[0], out[1]};
        }
        const P &p = driver.localPlanner;
        assert(!driver.illegalMotionFrames);
        if (mode == 2) {
            // 12 帧不可变。F13 迈出第一步仍在框内，F14 离开。
            assert(first == 13 && driver.collisions == 14 && driver.hitFrames.back() == 13);
            assert(p.escapes && p.noClearPlan);
        } else {
            assert(!driver.collisions && !p.noClearPlan);
            if (mode == 0) assert(first == 13);
            if (mode == 1) assert(first == 16 && p.earlyUpdates > 0);
            if (mode == 3) assert(first == -1 && p.updates == 4 && !p.earlyUpdates);
        }
    }
}

void checkMotionConfidence() {
    using namespace refuge;
    Row r{};
    r.v[3] = 2;
    Motion past{r, 0};
    r.v[4] = 2;
    past.remember(r, 1);
    r.v[4] = 4;
    auto m = observedMotion(r, &past.row, 1);
    assert(past.deviation(m, 2).x == 0);
    r.v[4] = 3;
    m = observedMotion(r, &past.row, 1);
    m.jitter = past.deviation(m, 2);
    assert(m.jitter.x > 0 && m.jitter.y == 0 && !past.deviation(m, 4).x);
    assert(extrapolateObserved(m, 60).v[4] == 63);
    auto near = Safety::forecastPadding(m, 13, 1), far = Safety::forecastPadding(m, 60, 1);
    assert(near.x > near.y && near.y == 1.5 && far.x > near.x && far.x <= 7.5);
    r.v[3] = 6;
    r.v[18] = 4;
    r.v[19] = -3;
    auto swept = observedMotion(r, nullptr, 0);
    assert(swept.vx == -1 && swept.vy == 3);
    r.v[18] = 64;
    assert(observedMotion(r, nullptr, 0).vx == 0);
}

// 三批弹先后经过相同的曲线。只有已经出现两次的那一段才允许影响投影。
void checkObservedPaths() {
    using namespace refuge;
    PathLibrary library;
    Row r{};
    r.v[3] = 2;
    r.v[6] = r.v[7] = 1;
    r.v[11] = 1;
    LearnedPath path;
    ObservationTrack track;
    for (int wave = 0; wave < 3; ++wave) {
        track = {};
        for (int age = 0; age <= (wave == 2 ? 5 : 25); ++age) {
            r.v[4] = age;
            r.v[5] = .05 * age * age;
            path = library.observe(track, r, 40 * wave + age);
            if (wave < 2)
                assert(!path.samples);
        }
    }
    Point d{};
    double length = 0;
    assert(path.project(13, d, length));
    assert(d.x == 13 && std::abs(d.y - 14.95) < 1e-6);
    assert(!path.project(21, d, length));
    struct Hint {
        double age, start, active, x, y, length, angle, rotationLeft, width;
    };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    motion[0] = {r, 1, .45};
    using Review = SafetyGrid<1, 1, 1, uint64_t, 1, 1>;
    Point target{18, 16.2};
    Review straight(target, motion, 33, 1, P::delay, lasers);
    motion[0].learned = path;
    Review curved(target, motion, 33, 1, P::delay, lasers);
    Safety local(target, motion, 33, 1, P::delay, lasers);
    assert(straight.free[0][0] && !curved.free[0][0]);
    assert(!(local.free[0][P::height / 2] & (Bits(1) << Safety::center)));
    r.v[4] = 6;
    r.v[5] = 42;
    assert(!library.observe(track, r, 86).samples && !track.samples);
    assert(!library.observe(track, r, 89).samples && track.born == 89);

    // 同帧齐射、静止目标前的匀速弹列都不能作为重复曲线的证据。
    PathSample same;
    same.add({}, 0, 1);
    same.add({}, 0, 1);
    assert(!same.repeated());
    for (int i = 0; i < 20; ++i) {
        r.v[4] = i;
        assert(!library.observe(track, r, 110 + i).samples);
    }
    assert(library.paths.size() == 1);

    // 两批向右伸展的光柱给第三批向上伸展的光柱提供轴向位移与长度。
    r = {};
    r.v[3] = 3;
    r.v[11] = r.v[12] = 1;
    r.v[15] = 6;
    for (int wave = 0; wave < 3; ++wave) {
        track = {};
        r.v[8] = wave == 2 ? 90 : 0;
        for (int age = 0; age <= (wave == 2 ? 4 : 24); ++age) {
            r.v[4] = wave == 2 ? 0 : age;
            r.v[5] = wave == 2 ? age : 0;
            r.v[7] = std::min(60, 8 + age * 4);
            path = library.observe(track, r, 200 + wave * 40 + age);
        }
    }
    assert(path.project(13, d, length));
    assert(std::abs(d.x) < 1e-6 && d.y == 13 && length == 60);
    r.v[8] = 60;
    assert(!library.observe(track, r, 285).samples);
    assert(!track.samples);
}

// 从宿主入口喂观测，覆盖周期检测到安全区计费的连接以及空帧失效。
void checkBeamCycleDriver() {
    using namespace refuge;
    refuge_reset(33);
    Row beam{};
    beam.v[1]=beam.v[11]=beam.v[12]=1;
    beam.v[3]=3; beam.v[4]=-100; beam.v[7]=200; beam.v[15]=4;
    double pos[]={0,-176};
    for(int t=0;t<=144;++t) {
        beam.v[5]=-120+12*((t/3)%16);
        refuge_observe(beam.v,1);
        refuge_step(pos[0],pos[1],pos);
        if(t<96) assert(!driver.localPlanner.cycle.period);
    }
    const auto &plan=driver.localPlanner;
    assert(plan.cycle.period==16 && plan.cycle.matches>0 && !plan.patternCost.empty());
    for(int t=145;t<=150;++t) refuge_step(pos[0],pos[1],pos);
    assert(!plan.cycle.period && plan.patternCost.empty());
    refuge_reset(33);
    assert(!driver.localPlanner.cycle.matches && driver.localPlanner.cycle.frames.empty());
}

void checkPatternCost() {
    using namespace refuge;
    struct Hint {
        double age, start, active, x, y, length, angle, rotationLeft, width;
    };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    P plan;
    Row beam{};
    beam.v[3] = 3;
    beam.v[4] = -100;
    beam.v[7] = 200;
    beam.v[11] = beam.v[12] = 1;
    beam.v[15] = 4;
    for (int k = 0; k <= 48; ++k) {
        beam.v[5] = -120 + 12 * (k % 16);
        plan.cycle.add(beam, 3 * k);
        plan.cycle.finish(3 * k);
        if (k < 32)
            assert(!plan.cycle.period);
    }
    assert(plan.cycle.period == 16);
    // F144 的首个可控层是 F157，就近取 F156 的相位，光柱在 y=-72。
    Point target{0, -72};
    Safety local(target, motion, 33, 1, P::delay, lasers);
    FieldSafety all({0, 0}, motion, 33, 1, P::delay, lasers);
    int i = P::fieldIndex(0, -72), j = P::index(Safety::center, P::height / 2);
    plan.scoreField(all);
    plan.score(local);
    int far = plan.field[0][i], near = plan.values[0][j];
    plan.patternRisk(all, local, 144);
    assert(plan.patternCost[0][i] > 0 && !plan.patternCost[0][P::fieldIndex(0, -120)]);
    assert((local.free[0][P::height / 2] & ~local.reliable[0][P::height / 2]) & (Bits(1) << Safety::center));
    assert((all.free[0][38] & ~all.reliable[0][38]) & (__uint128_t(1) << 48));
    plan.scoreField(all);
    plan.score(local);
    assert(plan.field[0][i] > far && plan.values[0][j] > near && plan.values[0][j] < P::wall);
    assert(plan.pending.empty());
    plan.cycle.finish(147);
    plan.patternRisk(all, local, 147);
    assert(!plan.cycle.period && plan.patternCost.empty());
    plan.pulses.note(0, target, {0, 3}, 15);
    plan.pulses.note(13, target, {0, 3}, 15);
    assert(!plan.pulses.recent.front().ready(13));
    plan.pulses.note(26, target, {0, 3}, 15);
    plan.patternRisk(all, local, 26);
    assert(plan.pulseUpdates == 1 && plan.patternCost[0][i] == P::pulseCost);
    plan.patternRisk(all, local, 40);
    assert(plan.patternCost.empty());
    for (int k = 0; k < 6; ++k) {
        plan.fronts.note({-60. + 4 * k, 0});
        plan.fronts.note({60. - 4 * k, 0});
        plan.fronts.finish(k);
    }
    assert(plan.fronts.cost(0, 0, 6) > 0 && !plan.fronts.cost(0, 0, 60));
}

void checkAimedCost() {
    using namespace refuge;
    struct Hint {
        double age, start, active, x, y, length, angle, rotationLeft, width;
    };
    std::unordered_map<int, Hint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    for (int sign : {-1, 1}) {
        for (bool blocked : {false, true}) {
            P plan;
            AimedStream fixed;
            for (int k = 0; k <= 7; ++k) {
                Point origin{144. * sign, 120};
                Point player{(123. + k * 3) * sign, -120};
                plan.stream.note(10 * k, player, origin, {(player.x - origin.x) / 80, -3});
                fixed.note(10 * k, {origin.x, -120}, origin, {0, -3});
            }
            assert(!fixed.active(70) && plan.stream.active(70) && !plan.stream.active(100));
            Point player{144. * sign, -120};
            Safety area(player, motion, 33, 1, P::delay, lasers);
            FieldSafety all({0, 0}, motion, 33, 1, P::delay, lasers);
            if (blocked)
                for (auto &rows : area.free)
                    for (auto &row : rows)
                        row &= ~Safety::range(Safety::center - 17, Safety::center + 17);
            plan.patternRisk(all, area, 70);
            assert(plan.patternCost[0][P::fieldIndex(123 * sign, -129)] > 0);
            auto before = area.free[0];
            plan.streamRisk(player, area, 70);
            assert(plan.stream.priced == 1 && plan.stream.pulls == int(!blocked));
            assert(plan.pending.empty() && area.free[0] == before);
            if (!blocked) {
                assert(plan.reserve[P::fieldIndex(player.x, player.y)] >
                       plan.reserve[P::fieldIndex(player.x + 26 * sign, player.y)]);
                player.x += 26 * sign;
                Safety after(player, motion, 33, 1, P::delay, lasers);
                plan.streamRisk(player, after, 85);
                assert(plan.stream.direction == -sign && !plan.stream.until && plan.pending.empty());
            }
        }
    }
}

// 连续三帧的同一弹列使用不同编号。实际扫掠仅 0.01 像素，弹列本身每帧下移 2 像素。
void checkRenewed() {
    using namespace refuge;
    RenewedTracks tracks;
    std::unordered_map<int64_t, Moving> motion;
    auto add = [&](int id, double x, double y, double length = 2) {
        Row r{};
        r.v[1] = id;
        r.v[2] = 1;
        r.v[3] = 6;
        r.v[4] = r.v[18] = x;
        r.v[5] = y;
        r.v[19] = y + .01;
        r.v[6] = length;
        r.v[7] = 2;
        r.v[11] = 1;
        int key = id * 65536;
        motion[key + 1] = observedMotion(r, nullptr, 0);
        Row circle = r;
        circle.v[2] = circle.v[3] = 0;
        motion[key] = observedMotion(circle, nullptr, 0);
        tracks.observe(r, motion);
    };
    for (int i = 0; i < 3; ++i) {
        tracks.begin();
        motion.clear();
        add(i + 1, 0, 30 - i * 2);
        add(i + 10, 20, 30 - i * 2, 60);
        add(i + 20, -30, 30 - i * 2);
        add(i + 30, -30, 30 - i * 2);
        if (i < 2)
            assert(!tracks.matches);
    }
    assert(tracks.matches == 1 && motion.at(3 * 65536).flow.y == -2);
    const auto &q = motion.at(3 * 65536 + 1);
    assert(q.flow.y == -2 && std::abs(q.vy + .01) < 1e-6);
    std::unordered_map<int, Driver::PhaseLaserHint> lasers;
    Safety local({0, 0}, motion, 33, 1, P::delay, lasers);
    FieldSafety all({0, 0}, motion, 33, 1, P::delay, lasers);
    assert(!(local.free[0][P::height / 2] & (Bits(1) << Safety::center)));
    assert(!(all.free[0][FieldSafety::height / 2] & (FieldSafety::Bits(1) << FieldSafety::center)));
    // 缺帧后不沿用旧速度，场地边缘的空间索引也必须有效。
    tracks.begin();
    tracks.begin();
    add(40, 0, 22);
    add(41, -300, -332);
    add(42, 300, 332);
    assert(!motion.at(40 * 65536 + 1).flow.y && tracks.matches == 1);
}

void checkGrowingShapes() {
    using namespace refuge;
    std::unordered_map<int, Driver::PhaseLaserHint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    auto &m = motion[0];
    m.row.v[4] = -60;
    m.row.v[3] = 3;
    m.row.v[7] = 12;
    m.row.v[12] = 1;
    m.row.v[15] = 4;
    m.growth = 4;
    Bits middle = Bits(1) << Safety::center;
    {
        Safety warning({0, 0}, motion, 33, 1, P::delay, lasers);
        assert((warning.free[0][32] & middle) && !(warning.reliable[0][32] & middle));
    }
    m.row.v[11] = 1;
    {
        Safety active({0, 0}, motion, 33, 1, P::delay, lasers);
        assert(!(active.free[0][32] & middle));
    }
    m.row = {};
    m.row.v[4] = 15;
    m.row.v[6] = m.row.v[7] = 3;
    m.row.v[11] = 1;
    m.growth = 1;
    Safety expanded({0, 0}, motion, 33, 1, P::delay, lasers);
    assert(!(expanded.free[0][32] & middle));
    // 真实判定和计分用的匀速预测不能被扩大。
    assert(!Shape(m.row).hit(0, 0) && extrapolateObserved(m, 13).v[6] == 3);
}

void checkBeamPreparation() {
    using namespace refuge;
    P plan;
    auto &p = plan.preparation;
    Row marker{};
    marker.v[1] = 1;
    marker.v[12] = 2;
    for (int i = 0; i <= 9; ++i) {
        marker.v[4] = i ? 0 : -40;
        p.observe(marker, i);
        p.finish(i);
        assert(p.zones.empty());
    }
    Row beam{};
    beam.v[1] = beam.v[11] = beam.v[12] = 1;
    beam.v[3] = 11;
    beam.v[6] = 40;
    beam.v[7] = 18;
    p.activate(beam, 10);
    p.observe(marker, 10);
    beam.v[8] = 1;
    p.activate(beam, 11);
    assert(p.profile.wait == 8 && p.profile.sweep > 0);
    marker.v[1] = 2;
    for (int t = 12; t <= 15; ++t) {
        marker.v[4] = t == 12 ? -40 : 0;
        p.observe(marker, t);
        p.finish(t);
    }
    assert(p.zones.size() == 1);
    std::unordered_map<int, Driver::PhaseLaserHint> lasers;
    std::unordered_map<int64_t, Moving> motion;
    FieldSafety all({0, 0}, motion, 33, 1, P::delay, lasers);
    Safety area({0, 0}, motion, 33, 1, P::delay, lasers);
    plan.patternRisk(all, area, 15);
    assert(plan.patternCost[0][P::fieldIndex(0, 0)] > 0);
    assert((area.free[0][32] & ~area.reliable[0][32]) & (Bits(1) << Safety::center));
    assert(plan.pending.empty());
    p.finish(16);
    assert(p.zones.empty());
}

void checkObservedMotion() {
    using namespace refuge;
    for (double turn : {-0.028, 0., 0.013}) {
        for (double ds : {-0.11, 0., 0.03}) {
            auto velocity = [&](int t) {
                double speed = std::max(0., 2. + ds*t);
                return Point{speed*std::cos(turn*t), speed*std::sin(turn*t)};
            };
            auto arc = ObservedArc::fit(velocity(-2), velocity(-1), velocity(0));
            Point real{};
            for (int t=1; t<=60; ++t) {
                real.x+=velocity(t).x; real.y+=velocity(t).y;
                auto projected=arc.displacement(2,0,t);
                assert(std::hypot(projected.x-real.x,projected.y-real.y)<1e-7);
            }
        }
    }
    assert(!ObservedArc::fit({0,-2},{0,-2},{2,0}).speed);
    assert(!ObservedArc::fit({0,-2},{0,0},{0,-2}).speed);
    AimedStream direct,fan,parallel;
    for(int i=0; i<9; ++i) {
        Point p{4.*i,-170};
        direct.begin(p); fan.begin(p); parallel.begin(p);
        for (double x : {-55.,55.}) {
            Point origin{x,70},v{(p.x-x)/60,-4};
            direct.detect(i*4,origin,v,false);
            fan.detect(i*4,origin,{v.x+.12*v.y,v.y-.12*v.x},true);
            parallel.detect(i*4,origin,{0,-4},true);
        }
        assert(int(direct.shots.size())==i+1);
    }
    assert(direct.active(32) && fan.active(32) && fan.fanWaves==9);
    assert(!parallel.active(32) && !fan.active(60));
}

void checkGrowingBeam() {
    using namespace refuge;
    Row a{};
    a.v[1]=1; a.v[3]=11; a.v[4]=40; a.v[6]=10; a.v[7]=4; a.v[11]=1; a.v[12]=1;
    Row b=a; b.v[4]+=4; b.v[6]+=4;
    auto m=observedMotion(b,&a,1);
    assert(m.growth==4 && m.vx==0);
    auto q=extrapolateObserved(m,15);
    assert(q.v[4]-q.v[6]==30 && q.v[4]+q.v[6]==178);
    assert(!observedMotion(b,&a,2).growth);
    b.v[4]=a.v[4];
    assert(!observedMotion(b,&a,1).growth);
    P planner;
    planner.startY=130;
    planner.exposed=true;
    assert(planner.rowCost(110)<planner.rowCost(130));
    planner.startY=-166;
    assert(planner.rowCost(-166)<planner.rowCost(-156));
}

#ifdef REFUGE_METRICS
void checkMotorMargin() {
    using namespace refuge;
    const auto saved=playerMotion;
    // 向右起步，若晚一帧，仍在原地。左侧子弹只在该落点帧生效。
    // x=3 使高速测试需要查到旧 2 px 范围以外的相邻空间格。
    auto delayed=[](int level,int input,double rate,double gap) {
        playerMotion=PlayerMotion(level);
        struct Input {Point p;int input;double rate;};
        std::vector<Input> commands;
        std::deque<std::pair<int,Frame>> frames;
        Difficulty d;
        Point p{3,0};
        for(int t=0;t<5;++t){
            commands.push_back({p,t<2?0:input,t==2?rate:1.});
            frames.emplace_back(t,Frame{});
            if(t==3){
                Row r{};
                r.v[3]=2;r.v[4]=p.x-gap-1;r.v[6]=r.v[7]=1;r.v[11]=1;
                frames.back().second.add(r,level);
            }
        }
        d.rows.resize(commands.size());
        d.motor(2,frames,commands);
        if(rate>0 && gap>=0){
            const double step=(input&4 ? playerMotion.slow : playerMotion.fast)*rate;
            assert(std::abs(d.motorRisk[2][1]-std::max(0.,1.-gap/step))<1e-6);
        }
        return d.rows[2];
    };
    assert(delayed(33,128,1,4.5)[4]==.5);
    assert(delayed(33,128,1,2.25)[4]==.5);
    assert(delayed(33,128,1,4.51)[4]==0);
    assert(delayed(33,132,1,2)[4]==.5);
    assert(delayed(33,132,1,2.01)[4]==0);
    assert(delayed(30,128,1,4)[3]==1);
    assert(delayed(30,128,1,4.01)[3]==0);
    assert(delayed(32,132,1,1.59)[4]==.5);
    assert(delayed(32,132,1,1.61)[4]==0);
    assert(delayed(30,128,.5,2.01)[4]==0);
    assert(delayed(30,128,.5,2)[4]==.5);
    // 冻结时基准和延迟动作落点相同，即使重叠也没有新增风险。
    assert(delayed(30,128,0,-.5)[4]==0);
    // F6 高速向右起步。首颗弹只碰提前五帧的轨迹，第二颗只碰晚五帧的轨迹。
    // 改为六帧才会相碰时，五档时机风险都应为零。
    for (int shift:{5,6}) {
        playerMotion=PlayerMotion(30);
        struct Input {Point p;int input;double rate;};
        std::vector<Input> commands;
        std::deque<std::pair<int,Frame>> frames;
        Difficulty d;
        for (int t=0;t<=23;++t) {
            commands.push_back({{4.*std::max(t-6,0),0},t<6?0:128,1.});
            frames.emplace_back(t,Frame{});
            if (t==6 || t==6+shift) {
                Row r{};
                r.v[3]=2;r.v[4]=t==6?4.*shift+1:-1;
                r.v[6]=r.v[7]=1;r.v[11]=1;
                frames.back().second.add(r,30);
            }
        }
        d.rows.resize(commands.size());
        d.motor(6,frames,commands);
        for (int j=0;j<10;++j) assert(d.motorRisk[6][j]==(shift==5 && j>=8?1.f:0.f));
        assert(d.motorRisk[6][10]==1 && d.motorRisk[6][11]==1 && d.motorRisk[6][12]==1);
    }
    // F5 松开右键，F7 按左。漏松键时 F8 位于 x=24，持续右移为 32，持续停下为 20。
    for (int x:{19,25}) {
        playerMotion=PlayerMotion(30);
        struct Input {Point p;int input;double rate;};
        std::vector<Input> commands;
        std::deque<std::pair<int,Frame>> frames;
        Difficulty d;
        for (int t=0;t<24;++t) {
            commands.push_back({{4.*(std::min(t,5)-std::max(0,t-7)),0},t<5?128:t<7?0:64,1.});
            frames.emplace_back(t,Frame{});
            if (t==8) {
                Row r{};r.v[3]=2;r.v[4]=x;r.v[6]=r.v[7]=1;r.v[11]=1;
                frames.back().second.add(r,30);
            }
        }
        d.rows.resize(commands.size());
        d.motor(5,frames,commands);
        assert(d.motorRisk[5][10]==0);
        assert(d.motorRisk[5][11]==(x==19?1.f:0.f));
        assert(d.motorRisk[5][12]==(x==25?1.f:0.f));
    }
    // 无方向时也保留速度档。6.75 px 是风神录高速的 1.5 帧步长。
    auto canWait=[](int input,double rate,double distance){
        playerMotion=PlayerMotion(33);
        playerMotion.rate=rate;
        Difficulty d;
        Row r{};
        r.v[3]=2;r.v[4]=distance+1;r.v[6]=r.v[7]=r.v[11]=1;
        std::deque<std::pair<int,Frame>> frames;
        frames.emplace_back(0,Frame{});
        frames.back().second.add(r,33);
        struct Input {Point p;int input;double rate;};
        std::vector<Input> commands{{{0,0},input,rate}};
        std::unordered_map<int64_t,Moving> motion{{1,observedMotion(r,nullptr,0)}};
        d.inventory({r});
        d.record(0,{0,0},false,motion,frames,commands);
        return d.exits.back().canWait;
    };
    assert(!canWait(0,1,6.75) && canWait(0,1,6.76));
    assert(!canWait(4,1,3) && canWait(4,1,3.01));
    assert(!canWait(4,.5,1.5) && canWait(4,.5,1.51));
    playerMotion=saved;
}

void checkSpiralIntersection() {
    using namespace refuge;
    FieldReading eye({0,0});
    // 同型同速、反向旋转的两条螺旋链，起始时刻在同一格相交。
    auto spiral=[](int t,int arm){
        Frame f;
        for(int sign:{-1,1})if(!arm||sign==arm){
            for(int j=0;j<32;++j){
                double r=36+1.25*j,omega=.014*sign,angle=.19*j*sign+omega*t;
                Row row{};
                row.v[1]=100+sign*(j+1);row.v[3]=2;row.v[11]=1;
                row.v[4]=r*std::cos(angle);row.v[5]=r*std::sin(angle);
                row.v[6]=row.v[7]=3;
                row.v[14]=-omega*row.v[5];row.v[15]=omega*row.v[4];
                f.add(row,33);
            }
        }
        return f;
    };
    auto start=spiral(0,0);
    auto groups=FieldReading::groups(start);
    auto render=[&](int t,int arm){
        return eye.raster(spiral(t,arm),groups,3,Difficulty::gap);
    };
    for(int t:{0,6,12,24}){
        auto left=render(t,-1),right=render(t,1),both=render(t,0);
        assert(left.walls.size()==1 && right.walls.size()==1 && both.walls.size()==2);
        for(int i=0;i<FieldReading::cells;++i){
            assert(both.open[i]==(left.open[i] && right.open[i]));
            assert(both.interior(i)==(left.interior(i) && right.interior(i)));
            assert(both.blocked[i]==(left.blocked[i] || right.blocked[i]));
        }
    }
}

void checkReading() {
    using namespace refuge;
    FieldReading eye({0,0});
    auto cell=[](int x,int y){
        return (FieldReading::radius+y)*FieldReading::side+FieldReading::radius+x;
    };
    // 两组弹链各自运动，先画各层，再取补集的交。只因相交而发生的
    // 分隔不产生额外形变或预判代价。改变加入顺序、重复相同层都不改变空区。
    FieldReading::Layer vertical,horizontal,left;
    for(int i=-15;i<=15;++i){
        vertical.bulk[cell(0,i)]=1;
        left.bulk[cell(-4,i)]=1;
        horizontal.bulk[cell(i,0)]=1;
    }
    FieldReading::Map before(eye.valid),after(eye.valid),reverse(eye.valid);
    before.intersect(0,left);before.intersect(1,horizontal);
    after.intersect(0,vertical);after.intersect(1,horizontal);
    reverse.intersect(1,horizontal);reverse.intersect(0,vertical);
    for(int i=0;i<FieldReading::cells;++i){
        assert(after.open[i]==(eye.valid[i] && !vertical.bulk[i] && !horizontal.bulk[i]));
        assert(after.bulk[i]==(vertical.bulk[i] || horizontal.bulk[i]));
    }
    assert(after.open==reverse.open && after.depth[cell(0,0)]==2);
    FieldReading::Sample change{},wrong{};
    eye.changes(before,after,&reverse,change);
    eye.changes(before,after,&before,wrong);
    assert(change[4]>0 && !change[5] && !change[6]);
    assert(!change[16]&&!change[17]&&change[18]>0&&!change[20]);
    assert(wrong[16]>0 && wrong[17]>0 && wrong[20]>0);
    assert(eye.roomError(before,after)>0 && !eye.roomError(after,reverse));
    reverse.intersect(2,vertical);
    assert(!eye.roomError(after,reverse));
    // 两层各覆盖 10 格，叠在一起超过 5×5 的半数。层间不得互相补齐一堵墙。
    FieldReading::Layer top,bottom;
    for(int i=-2;i<=2;++i)for(int j=1;j<=2;++j){
        top.blocked[cell(i,j)]=1;
        bottom.blocked[cell(i,-j)]=1;
    }
    top.contours(eye.valid);bottom.contours(eye.valid);
    FieldReading::Map slot(eye.valid);
    slot.intersect(0,top);slot.intersect(1,bottom);
    assert(slot.open[cell(0,0)]);
    // 即使两种来弹很近，也不能跨组连线。在投影起点确定分组。
    Frame crossed;
    for(int j:{-1,1}){
        Row r{};
        r.v[1]=j+2;r.v[3]=2;r.v[4]=10*j;r.v[6]=r.v[7]=2;
        r.v[11]=1;r.v[14]=.4*j;
        crossed.add(r,33);
    }
    auto groups=FieldReading::groups(crossed);
    auto gaps=eye.raster(crossed,groups,3,Difficulty::gap);
    assert(gaps.walls.size()==2 && gaps.open[cell(0,0)]);
    // 贴版边的无弹空场没有需要识别的边界。
    FieldReading corner({160,-208});
    FieldReading::Map empty(corner.valid);
    FieldReading::Sample full{};
    corner.changes(empty,empty,&empty,full);
    assert(full[19]==1 && !full[20]);
    // 大片危险中有空洞，大空区中有独立散弹。粗图不能覆盖精确图。
    FieldReading::Layer layers;
    for(int y=-5;y<=5;++y)for(int x=-10;x<=0;++x)layers.blocked[cell(x,y)]=1;
    layers.blocked[cell(-5,0)]=0;
    layers.blocked[cell(5,0)]=1;
    layers.contours(eye.valid);
    assert(layers.bulk[cell(-5,0)]&&!layers.blocked[cell(-5,0)]);
    assert(!layers.bulk[cell(5,0)]&&layers.blocked[cell(5,0)]);
    auto line=[](bool fan){
        Frame frame;
        for(int j=-3;j<=3;++j){
            Row r{};
            r.v[1]=j+10;r.v[3]=2;r.v[4]=4;r.v[5]=j*10;
            r.v[6]=r.v[7]=2;r.v[11]=1;r.v[14]=fan?j*.8:0;r.v[15]=-3;
            frame.add(r,33);
        }
        return frame;
    };
    Frame clear,train=line(false),fan=line(true);
    const Frame *past[]={&train,&train,&train},*miss[]={&clear,&clear,&clear};
    auto regular=eye.measure(train,train,clear,past,3,Difficulty::gap);
    auto unrecognized=eye.measure(train,train,clear,miss,3,Difficulty::gap);
    auto varied=eye.measure(fan,fan,clear,miss,3,Difficulty::gap);
    assert(regular[1]<varied[1] && regular[3]<varied[3]);
    assert(!regular[9]&&!regular[12]&&!regular[21]);
    assert(unrecognized[9]>0&&unrecognized[12]>0&&unrecognized[21]>0);
    // 同一排弹形成空区的边界。用过去两次观测外推整排运动，
    // 再让一颗脱队，原排不能替它抵扣新增的局部风险。
    auto wave=[](int step,bool stray){
        Frame f;
        for(int i=0;i<7;++i){
            Row r{};
            r.v[1]=i+1;r.v[3]=2;r.v[4]=(i-3)*12;r.v[5]=18-6*step;
            if(i==3&&stray)r.v[5]-=16;
            r.v[6]=r.v[7]=3;r.v[11]=1;r.v[15]=-1;
            f.add(r,33);
        }
        return f;
    };
    auto prev2=wave(0,false),prev1=wave(1,false),stable=wave(2,false),stray=wave(2,true);
    auto members=FieldReading::groups(prev1);
    auto fit=FieldReading::formations(prev2,prev1,stable,members);
    auto broken=FieldReading::formations(prev2,prev1,stray,members);
    auto id=FieldReading::identity(stable.shapes[3]);
    assert(fit.at(id)>.99&&broken.at(id)<.001);
    assert(broken.at(FieldReading::identity(stable.shapes[1]))>.99);
    const Frame *seen[]={&stable,&stable,nullptr};
    auto smooth=eye.measure(stable,prev1,prev2,seen,3,Difficulty::gap);
    auto drift=eye.measure(stray,prev1,prev2,seen,3,Difficulty::gap);
    assert(smooth[25]>.8 && smooth[26]>.99 && drift[26]<smooth[26]);
}

void checkPhysicalKeys() {
    using namespace refuge;
    const auto saved=playerMotion;
    playerMotion=PlayerMotion(29);
    // 最小余量只在时间上错开，原先的贴弹不能当成新增风险。
    Difficulty::Encounter pass;
    pass.observe(2,.7,2);
    assert(pass.observe(.7,2,2)==0);
    for(int i=0;i<5;++i)assert(pass.observe(3,3,2)==0);
    assert(std::abs(pass.observe(1.5,1.,2)-.25)<1e-6);
    assert(pass.observe(.1,0.,2)==1);
    struct Input {Point p; int input; double rate;};
    std::vector<Input> commands;
    std::deque<std::pair<int,Frame>> frames;
    Difficulty d;
    const int right=Difficulty::keyOffset+3*Difficulty::edgeSize;
    const int up=Difficulty::keyOffset;
    Point p{0,0};
    for(int t=0;t<60;++t) {
        // 向右长按期间插入低速和上键，松开后再次按右。只有漏掉第一次右键
        // 才会在第 49 帧到 (8,12)，此时早已超过按下端的短期时机试验。
        const int k=((t>=5&&t<39)||(t>=45&&t<47)?128:0) |
                    (t>=7&&t<39?4:0) | (t>=6&&t<11?16:0);
        commands.push_back({p,k,1});
        p=Difficulty::moveKey(playerMotion,p,k);
        frames.emplace_back(t,Frame{});
        if(t==49) {
            Row r{};
            r.v[3]=2;r.v[4]=8;r.v[5]=12;r.v[6]=r.v[7]=.5;r.v[11]=1;
            frames.back().second.add(r,29);
        }
        d.keySamples.emplace_back();
        d.sampleOmissions(t,frames.back().second,commands);
        d.sampleEdges(t-17,frames,commands);
        if(frames.size()>22)frames.pop_front();
    }
    for(int t=43;t<60;++t)d.sampleEdges(t,frames,commands);
    const auto &keys=d.keySamples;
    for(int i=0;i<60;++i) {
        assert(keys[i][right]==(i==5||i==45?1:i==39||i==47?-1:0));
        assert(keys[i][up]==(i==6?1:i==11?-1:0));
    }
    assert(keys[5][right+2]==5 && keys[45][right+2]==2);
    assert(keys[5][right+Difficulty::edgeSize-1]==1);
    assert(keys[45][right+Difficulty::edgeSize-1]==0);
    assert(keys[6][up+Difficulty::edgeSize-1]==0);
    // 松开右键延后一帧的风险只归到右键抬起端。
    Row r{};
    r.v[3]=2;r.v[4]=commands[47].p.x+4;r.v[5]=commands[47].p.y;
    r.v[6]=r.v[7]=.5;r.v[11]=1;
    frames.at(48-frames.front().first).second.add(r,29);
    d.sampleEdges(47,frames,commands);
    assert(keys[47][right+4]==1 && keys[47][right+3]==0);
    // 无间隔折返时，换向点可以提前。连续两个相反方向不能被模拟成静止。
    {
        Difficulty turn;
        frames.clear();commands.clear();p={0,0};
        for(int t=0;t<12;++t){
            int k=4|(t<5?64:128);
            commands.push_back({p,k,1});
            p=Difficulty::moveKey(playerMotion,p,k);
            auto &field=frames.emplace_back(t,Frame{}).second;
            if(t==5){
                Row b{};
                b.v[3]=2;b.v[4]=-6;b.v[6]=b.v[7]=.5;b.v[11]=1;
                field.add(b,29);
            }
            turn.keySamples.emplace_back();
        }
        turn.sampleEdges(5,frames,commands);
        assert(turn.keySamples[5][right+1]==5);
        assert(turn.keySamples[5][right+3]==1);
    }
    // 6 帧向右。单端提前或延后 1 帧仍留有余量，同时伸长 2 帧则在
    // 松开 26 帧后撞上，已经超出旧试验与弹场缓存。移走碰撞物后应归零。
    for(bool occupied:{true,false}){
        Difficulty trial;
        frames.clear();commands.clear();p={0,0};
        for(int t=0;t<65;++t){
            int k=4|(t>=8&&t<14?128:0);
            commands.push_back({p,k,1});
            p=Difficulty::moveKey(playerMotion,p,k);
            auto &f=frames.emplace_back(t,Frame{}).second;
            if(occupied && t==40){
                Row b{};
                b.v[3]=2;b.v[4]=16.5;b.v[6]=b.v[7]=.5;b.v[11]=1;
                f.add(b,29);
            }
            trial.keySamples.emplace_back();
            trial.sampleOmissions(t,f,commands);
            trial.sampleLengths(t-1-Difficulty::maxShift,frames,commands);
            trial.sampleEdges(t-17,frames,commands);
            if(frames.size()>22)frames.pop_front();
        }
        const auto &press=trial.keySamples[8];
        assert(press[right+3]==0 && trial.keySamples[14][right+4]==0);
        assert(press[right+5]==int(occupied));
        assert(press[Difficulty::pairOffset+3*Difficulty::timingCount]==int(occupied));
    }
    playerMotion=saved;
}

void checkSafetyMeasurement() {
    using namespace refuge;
    Difficulty sampler;
    auto bullet=[](double x,double y,double vx,double vy) {
        Moving b{};
        b.row.v[3]=2;b.row.v[4]=x;b.row.v[5]=y;
        b.row.v[6]=b.row.v[7]=2;b.row.v[11]=1;
        b.row.v[14]=vx;b.row.v[15]=vy;
        b.vx=vx;b.vy=vy;
        return b;
    };
    // 两颗弹方向不同，但只有一颗接近，不应产生来向分歧。
    Point p{0,0};
    sampler.views.push_back({0,p,{bullet(0,12,0,-2),bullet(12,0,2,0)}});
    Difficulty::Vision v{};
    Difficulty::Result old{};
    sampler.sight(0,p,old,v,3);
    assert(old[6]>.3&&v[0]<1e-6);
    sampler.views.back().visible[1]=bullet(12,0,-2,0);
    sampler.sight(0,p,old,v,3);
    assert(v[0]>.3&&std::abs(old[6]-v[0])<1e-6);
    {
        Difficulty timed;
        std::deque<std::pair<int,Frame>> frames;
        struct Input { Point p; int input; double rate; };
        std::vector<Input> commands;
        for(int t=0;t<=24;++t) {
            Row r{};
            r.v[3]=2;r.v[5]=t<24?1:0;r.v[6]=r.v[7]=2;
            r.v[11]=t==24;r.v[15]=-1;r.v[16]=t<24?2:1;
            r.v[17]=t<24?16:0;r.v[19]=24-t;
            std::unordered_map<int64_t,Moving> motion{{1,observedMotion(r,nullptr,0)}};
            frames.emplace_back(t,Frame{});
            frames.back().second.add(r,29);
            commands.push_back({p,0,t==1?.5:1.});
            timed.inventory({r});
            timed.record(t,p,false,motion,frames,commands);
            assert(timed.keySamples.back()[Difficulty::rateOffset]==commands.back().rate);
        }
        assert(!timed.rows.back()[7] && !timed.rows.back()[10]);
        timed.views.front().visible.clear();
        Difficulty::Result out{};
        Difficulty::Vision vision{};
        timed.sight(24,p,out,vision,3);
        assert(!out[7] && out[10]>0);
    }
    // 光头匀速伸到自机附近，过去 12/24 帧都已能预见。去掉伸长信息才会漏判。
    {
        Difficulty beams;
        for(int t=0;t<=24;t+=3) {
            Moving m{};
            auto &r=m.row.v;
            r[3]=3; r[4]=-70; r[7]=30+2*t; r[11]=r[12]=1; r[15]=4;
            m.growth=2;
            beams.views.push_back({t,p,{m}});
        }
        Difficulty::Result out{};
        Difficulty::Vision vision{};
        beams.sight(24,p,out,vision,3);
        assert(!out[7] && !out[10]);
        beams.views.front().visible.front().growth=0;
        beams.sight(24,p,out,vision,3);
        assert(!out[7] && out[10]>0);
    }
    // 静止的墙只改变初始可用出口。原先能走的方向在墙不动时不会被反复扣分。
    Frame wall;
    wall.add(bullet(12,0,0,0).row,33);
    for(int t=0;t<=24;t+=3) {
        Difficulty::Vision z{};
        sampler.observeExits(t,p,wall,z,3);
        assert(!z[1]&&!z[2]&&!z[3]&&!z[4]);
        if(t==12)assert(z[5]>0&&z[5]<1);
    }
    // 原地失守时，沿原方向仍可前进则无需改向。换成全面封闭后，按同一起点的
    // 首次失守时间结算，12 帧到 15 帧之间不应出现紧迫度回升。
    for(int arrival=3;arrival<=24;arrival+=3) {
        Frame clear,center,blocked;
        center.add(bullet(0,0,0,0).row,33);
        auto row=bullet(0,0,0,0).row;
        row.v[6]=row.v[7]=140;
        blocked.add(row,33);
        for(bool sealed:{false,true}) {
            Difficulty d;
            Difficulty::KeySample sample{};
            for(int t=0;t<=24;t+=3) {
                Difficulty::Vision z{};
                d.observeExits(t,p,t<3?clear:sealed&&t>=arrival?blocked:center,z,1,128,&sample);
                if(!t)assert(Difficulty::countExits(d.exits.front().start)==32);
                if(t<24)assert(!sample[0]&&!sample[1]);
            }
            assert(sample[0]==1 && sample[1]==(sealed?(27-arrival)/24.f:0.f));
        }
    }
    // 横排在前半窗和后半窗分别压到原位置。后半窗只统计此前幸存的方案。
    for(int arrival:{6,18}) {
        sampler.exits.clear();
        Frame clear,closed;
        auto row=bullet(0,0,0,0).row;
        row.v[6]=row.v[7]=32;
        closed.add(row,33);
        for(int t=0;t<=24;t+=3) {
            Difficulty::Vision z{};
            sampler.observeExits(t,p,t<arrival?clear:closed,z,3);
            if(t==12) {
                assert(z[1]==(arrival==6?1.f:0.f));
                assert(z[3]==(arrival==6?.75f:0.f));
            } else if(t==24) {
                assert(z[2]==(arrival==18?1.f:0.f));
                assert(z[4]==(arrival==18?.75f:0.f));
            }
        }
    }
}
#endif

int main() {
#ifdef REFUGE_METRICS
    checkMotorMargin();
    checkPhysicalKeys();
    checkReading();
    checkSpiralIntersection();
    checkSafetyMeasurement();
#endif
    checkGrowingBeam();
    checkObservedMotion();
#if defined(_WIN32) && defined(REFUGE_METRICS)
    refuge::Frame real;
    refuge::Row circle{};
    circle.v[4]=4.5; circle.v[5]=-176;
    circle.v[6]=circle.v[7]=2; circle.v[11]=1;
    real.add(circle,37);
    assert(real.observedHit({6.5,-176})==0);
    assert(real.observedHit({4.5,-174})==0);
    assert(real.observedHit({6.500001,-176})<0);
    assert(real.observedHit({4.5,-173.999999})<0);
#endif
    checkConvexProjection<refuge::LocalSafety>();
    checkConvexProjection<refuge::FieldSafety>();
    checkForecast();
    checkBulletPause();
    checkObservedRestart();
    checkTimedEmitter();
    checkClearance();
    checkCaptureMode();
    checkReplayStyle();
    checkDistant<Safety>();
    checkDistant<refuge::FieldSafety>();
    checkInputHistory();
    checkPrecision();
    checkHold();
    checkUniformWidths();
    checkTiming<Safety>();
    checkTiming<refuge::FieldSafety>();
    checkExits();
    checkClosing();
    checkField();
    checkReserve();
    checkPassing();
    checkPropagation();
    checkMotionConfidence();
    checkRenewed();
    checkGrowingShapes();
    checkBeamPreparation();
    checkObservedPaths();
    checkPatternCost();
    checkBeamCycleDriver();
    checkAimedCost();
    checkContinuation();
    checkRecoveryAndReview();
    for (int sign : {-1, 1}) {
        checkGaps<1>(sign);
        checkGaps<P::stride>(sign);
    }
    P::PixelRoom room;
    auto expected = [](int m) {
        int deficiency = int(std::round(32 * std::max(0., 1 - 8. * m / P::full)));
        return int(std::round(6 * (1 - double(m) / P::full))) + (deficiency * deficiency + 8) / 16;
    };
    assert(expected(0) == 70 && expected(P::full / 16) == 22 && expected(P::full / 8) == 5);
    assert(expected(P::full / 2) == 3 && expected(P::full) == 0);
    for (int m = 0; m <= P::full; ++m) {
        auto cost = P::areaCost(P::Lane{} + uint16_t(m));
        uint16_t first;
        std::memcpy(&first, &cost, sizeof(first));
        assert(first == expected(m));
    }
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
        room.update(g);
        if (!trial)
            assert(room.mass[P::index(32, 32)] == P::full);
        for (int y = 0; y < P::height; ++y)
            for (int x = 0; x < P::side; ++x) {
                int i = P::index(x, y);
                assert(room.mass[i] <= P::full);
                assert(room.q[i] == P::PixelRoom::quality(before[i]));
                if (before[i] != P::wall)
                    assert(g[i] == before[i] + expected(room.mass[i]));
                assert((before[i] == P::wall) == (g[i] == P::wall));
                hash = hash * 31u + room.mass[i];
            }
    }
    std::printf("%08x\n", hash);
}

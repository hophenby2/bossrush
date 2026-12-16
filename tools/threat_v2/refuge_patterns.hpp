// 同一枚弹连续三次速度观测。只拟合已经持续的变化，停止或突变即失效。
struct ObservedArc {
    double speed = 0, acceleration = 0, turn = 0;
    int restartAt = 0;
    Point restartVelocity{};
    static ObservedArc fit(Point a, Point b, Point c) {
        if (std::abs(c.x-b.x)+std::abs(c.y-b.y)<.00008) return {};
        const double x = std::hypot(a.x,a.y), y = std::hypot(b.x,b.y), z = std::hypot(c.x,c.y);
        if (std::min({x,y,z}) < .04 || std::abs(z-y) > .3 || std::abs(x+z-2*y) > .002)
            return {};
        auto angle = [](Point u, Point v) {
            return std::atan2(u.x*v.y-u.y*v.x, u.x*v.x+u.y*v.y);
        };
        const double t = angle(b,c);
        if (std::abs(t) > .1 || std::abs(t-angle(a,b)) > .0005)
            return {};
        double ds = std::abs(z-x) > .001 ? (z-x)*.5 : 0.;
        double da = std::abs(t) > .0002 ? t : 0.;
        return {ds || da ? z : 0., ds, da};
    }
    Point displacement(double vx, double vy, int k) const {
        if (!speed) return {vx*k, vy*k};
        // 只按本局反复观测到的重启规律延长。恢复的第一帧已按新速度走一步。
        if (restartAt && k >= restartAt) {
            int n = restartAt - 1;
            double scale = n*(1 + .5*(n+1)*acceleration/speed);
            return {vx*scale + (k-n)*restartVelocity.x, vy*scale + (k-n)*restartVelocity.y};
        }
        // 未观察到稳定的后段，按原规则在零速截断。
        if (acceleration < 0 && speed + acceleration*k < 0)
            k = int(speed / -acceleration);
        if (!turn) {
            double scale = k*(1 + .5*(k+1)*acceleration/speed);
            return {vx*scale, vy*scale};
        }
        // 第 j 帧的速度为 (v + j·dv) exp(i·j·da)，用等比数列求和。
        const std::complex<double> rot(std::cos(turn), std::sin(turn));
        const std::complex<double> last(std::cos(turn*k), std::sin(turn*k));
        auto sum = rot*(last-1.)/(rot-1.);
        if (acceleration) sum += (acceleration/speed)*((double(k)*last*rot-sum)/(rot-1.));
        auto delta = std::complex<double>(vx,vy)*sum;
        return {delta.real(),delta.imag()};
    }
};

// 仅记录同尺寸、同减速量的直线弹在预计归零时实际发生的运动。
// 证据逐局重置，预测值复制进当帧快照，后续观察不能反过来修正以前的预测。
struct RestartHistory {
    struct Group {
        double speed = 0;
        int count = 0;
        int64_t last = 0;
        bool straight = true, aimed = true;
    };
    using Key = std::array<int,3>;
    std::map<Key,Group> samples;
    static Key key(const Row &r, double decel) {
        return {int(std::round(r.v[6]*8)),int(std::round(r.v[7]*8)),int(std::round(decel*1000))};
    }
    void observe(const Row &r, Point a, Point b, int64_t id, Point player) {
        double x = std::hypot(a.x,a.y), y = std::hypot(b.x,b.y);
        if (y<.015 || y>.3 || std::abs(x-2*y)>.002 || a.x*b.x+a.y*b.y<.999*x*y) return;
        auto k = key(r,y);
        if (samples.size()>=256 && !samples.count(k)) return;
        auto &g=samples[k];
        if ((!g.straight && !g.aimed) || (g.count && g.last==id)) return;
        double vx=r.v[14], vy=r.v[15], speed=std::hypot(vx,vy);
        if (speed<.4 || speed>32 || (g.count && std::abs(g.speed-speed)>.02)) {
            g.straight=g.aimed=false;
            return;
        }
        // 只检验已发生的转向。若多次都朝向当时的自机，可用当前自机位置估计下一次瞄准。
        double dx=player.x-r.v[4]+vx,dy=player.y-r.v[5]+vy,distance=std::hypot(dx,dy);
        g.straight &= vx*b.x+vy*b.y>=.999*speed*y;
        g.aimed &= distance>1 && vx*dx+vy*dy>=.998*speed*distance;
        g.speed += (speed-g.speed)/++g.count;
        g.last=id;
    }
    void apply(const Row &r, ObservedArc &arc, Point player) const {
        if (arc.turn || arc.acceleration>=-.015 || samples.empty()) return;
        auto it=samples.find(key(r,-arc.acceleration));
        if (it==samples.end() || it->second.count<3) return;
        const auto &g=it->second;
        if(!g.straight && !g.aimed) return;
        double steps=arc.speed/-arc.acceleration;
        if (steps<.75 || steps>128 || std::abs(steps-std::round(steps))>.15) return;
        int frame=int(std::round(steps));
        Point direction{r.v[14],r.v[15]};
        if(!g.straight){
            Point offset=arc.displacement(direction.x,direction.y,frame-1);
            direction={player.x-r.v[4]-offset.x,player.y-r.v[5]-offset.y};
        }
        double length=std::hypot(direction.x,direction.y);
        if(length<.001)return;
        arc.restartAt=frame;
        arc.restartVelocity={direction.x*g.speed/length,direction.y*g.speed/length};
    }
};

// 只学习本局已经观测到的几何。输入为场内形状、宿主帧与自机位置，无关卡或脚本参数。
// 按观测年龄叠加同类运动。不保存未来程序，也不把统计结果当成真实碰撞。
struct PathSample {
    Point offset{};
    double length = 0;
    int first = -1, last = -1;
    bool conflict = false;
    void add(Point d, double len, int tick) {
        if (first < 0) {
            first = tick;
            offset = d;
            length = len;
        }
        if (std::hypot(d.x - offset.x, d.y - offset.y) > .8 || std::abs(len - length) > .5)
            conflict = true;
        last = tick;
    }
    bool repeated() const { return !conflict && last > first; }
};
using PathSamples = std::vector<PathSample>;

struct LearnedPath {
    const PathSamples *samples = nullptr;
    int age = 0;
    Point axis{1, 0};
    bool project(int lead, Point &delta, double &length) const {
        if (!samples || lead < 0 || age + lead >= int(samples->size()))
            return false;
        const auto &a = (*samples)[age], &b = (*samples)[age + lead];
        if (!a.repeated() || !b.repeated())
            return false;
        double dx = b.offset.x - a.offset.x, dy = b.offset.y - a.offset.y;
        delta = {axis.x * dx - axis.y * dy, axis.y * dx + axis.x * dy};
        length = b.length;
        return true;
    }
};

struct ObservationTrack {
    int born = -1, last = -2;
    Point origin{}, initial{};
    double startLength = 0, angle = 0;
    PathSamples *samples = nullptr;
    bool active = false;
};

struct PathLibrary {
    using Signature = std::array<int, 7>;
    std::map<Signature, PathSamples> paths;
    int curved = 0, beams = 0, bodies = 0;
    // 用实际位置差匹配前缀。光柱在自身朝向下比较伸长与平移，允许不同发射角。
    LearnedPath observe(ObservationTrack &track, const Row &row, int tick) {
        const auto *r = row.v;
        const int kind = int(r[3]);
        const bool laser = kind == 3 && r[6] == 0 && r[14] == 0 && r[12] == 1;
        const bool body = kind == 9 && r[12] == 0;
        if (r[11] != 1 || !(laser || body || (kind <= 2 && r[12] == 0)))
            return {};
        if (track.last == tick)
            return {};
        if (track.last != tick - 1 || track.born < 0) {
            track = {};
            track.born = tick;
            track.origin = {r[4], r[5]};
            track.angle = r[8];
            track.startLength = r[7];
        }
        track.last = tick;
        const int age = tick - track.born;
        if (age < 1 || age > 420)
            return {};
        Point axis{1, 0}, d{r[4] - track.origin.x, r[5] - track.origin.y};
        if (laser) {
            if (std::abs(std::remainder(r[8] - track.angle, 360.)) > .1) {
                track = {};
                return {};
            }
            axis = {std::cos(r[8] * pi / 180), std::sin(r[8] * pi / 180)};
            d = {axis.x * d.x + axis.y * d.y, axis.x * d.y - axis.y * d.x};
        }
        if (age == 1)
            track.initial = d;
        if (age == 4) {
            const Point v = track.initial;
            const double speed = std::hypot(v.x, v.y);
            if (speed > 32 || (!body && !laser && (speed < .25 || std::hypot(d.x - 4 * v.x, d.y - 4 * v.y) < .045)))
                return {};
            if (laser && r[7] <= track.startLength + 1)
                return {};
            auto bin = [](double a) { return int(std::round(a * 16)); };
            Signature key{kind,    bin(laser ? r[15] : r[6]), bin(track.startLength), bin(v.x), bin(v.y), bin(d.x),
                          bin(d.y)};
            if (paths.size() < 512 || paths.count(key))
                track.samples = &paths[key];
        }
        if (!track.samples)
            return {};
        auto &path = *track.samples;
        if (age >= int(path.size()))
            path.resize(age + 1);
        auto &sample = path[age];
        sample.add(d, laser ? r[7] : 0, tick);
        if (sample.conflict) {
            track.samples = nullptr;
            return {};
        }
        if (!sample.repeated() || age + 13 >= int(path.size()) || !path[age + 13].repeated())
            return {};
        ++(laser ? beams : body ? bodies : curved);
        return {&path, age, axis};
    }
};

// 只从已亮起的等宽光柱生成覆盖图。按空间占用寻找周期，允许换一批对象 ID。
struct BeamCycle {
    static constexpr int step = 3, pitch = 8, height = 448 / pitch;
    using Mask = std::array<uint64_t, height>;
    Mask now{};
    std::deque<Mask> frames;
    int period = 0, matches = 0, candidate = 0, streak = 0;
    void add(const Row &row, int tick) {
        const double *r = row.v;
        if (tick % step || r[3] != 3 || r[11] != 1 || r[12] != 1 || r[6] || r[14] || r[15] <= 0)
            return;
        const double co = std::cos(r[8] * pi / 180), si = std::sin(r[8] * pi / 180);
        // 先用场地裁剪，以免场外超长光柱产生无穷采样。
        double from = 0, to = r[7];
        auto clip = [&](double p, double d, double bound) {
            if (std::abs(d) < 1e-9)
                return;
            double a = (-bound - p) / d, b = (bound - p) / d;
            from = std::max(from, std::min(a, b));
            to = std::min(to, std::max(a, b));
        };
        clip(r[4], co, 192);
        clip(r[5], si, 224);
        for (double u = std::ceil(from / 4) * 4; u <= to; u += 4) {
            int x = int(std::floor((r[4] + u * co + 192) / pitch));
            int y = int(std::floor((r[5] + u * si + 224) / pitch));
            if (unsigned(x) < 48 && unsigned(y) < height)
                now[y] |= uint64_t(1) << x;
        }
    }
    static bool matchesMask(const Mask &a, const Mask &b) {
        int diff = 0, total = 0;
        for (int y = 0; y < height; ++y) {
            diff += __builtin_popcountll(a[y] ^ b[y]);
            total += __builtin_popcountll(a[y] | b[y]);
        }
        return total >= 12 && 16 * diff <= total;
    }
    void finish(int tick) {
        if (tick % step)
            return;
        frames.push_front(now);
        now.fill(0);
        if (frames.size() > 512)
            frames.pop_back();
        int found = 0;
        if (frames.size() >= 32 && frames.front() != Mask{} && !matchesMask(frames[0], frames[7])) {
            for (int lag = 12; lag + 19 < int(frames.size()) && 2 * lag < int(frames.size()); ++lag) {
                if (!matchesMask(frames[0], frames[lag]) || !matchesMask(frames[7], frames[lag + 7]) ||
                    !matchesMask(frames[19], frames[lag + 19]) || !matchesMask(frames[0], frames[2 * lag]))
                    continue;
                found = lag;
                break;
            }
        }
        streak = found && found == candidate ? streak + 1 : int(found != 0);
        candidate = found;
        period = streak >= 4 ? found : 0;
        matches += period != 0;
    }
    const Mask &forecast(int lead) const {
        int phase = ((lead + step / 2) / step) % period;
        return frames[phase ? period - phase : 0];
    }
};

// 记录同一小片区域重复出现、初始速度一致的波次。只作为潜在危险，不补入真实弹幕。
struct PulseStream {
    struct Pulse {
        Point origin{}, velocity{};
        double radius = 0;
        int tick = -1, interval = 0, count = 0;
        bool paired = false;
        bool ready(int now) const { return (count >= 2 || paired) && now - tick <= interval; }
    };
    std::vector<Pulse> recent;
    void note(int t, Point p, Point v, double radius) {
        if (radius < 8 || radius > 128 || std::hypot(v.x, v.y) < .5 || std::hypot(v.x, v.y) > (radius >= 32 ? 32 : 20))
            return;
        for (auto &s : recent) {
            if (std::hypot(s.origin.x - p.x, s.origin.y - p.y) > (radius >= 32 ? radius * .12 : 3.) ||
                std::abs(s.radius - radius) > 1 || std::hypot(s.velocity.x - v.x, s.velocity.y - v.y) > .08)
                continue;
            int dt = t - s.tick;
            if (!dt)
                return;
            s.count = dt >= 4 && dt <= 120 ? (std::abs(s.interval - dt) <= 1 ? s.count + 1 : 1) : 0;
            s.interval = dt;
            s.tick = t;
            s.origin = p;
            s.velocity = v;
            s.paired = false;
            // 独立位置同时重复可以互相印证。单个源必须观察到连续两个相同间隔。
            if (s.count)
                for (auto &other : recent)
                    if (other.tick == t && other.count && other.interval == dt &&
                        std::hypot(other.origin.x - p.x, other.origin.y - p.y) > radius + other.radius)
                        other.paired = s.paired = true;
            return;
        }
        if (recent.size() < 128)
            recent.push_back({p, v, radius, t});
    }
    void expire(int tick) {
        recent.erase(std::remove_if(recent.begin(), recent.end(), [=](const Pulse &s) { return tick - s.tick > 120; }),
                     recent.end());
    }
};

// 用同源重复射线到自机的横向误差辨识自机狙。固定弹列碰巧穿过静止自机时不锁定。
struct AimedStream {
    struct Ray {
        Point origin, velocity;
        int tick;
    };
    std::deque<Ray> shots;
    Point anchor{};
    int interval = 0, followed = -10000, direction = 0;
    int priced = 0, pulls = 0, turns = 0, cooldown = 0, until = 0;
    double edge = 0, startX = 0;
    // 只在起动、首次可测速或突然折向时登记。只保留已发生的线索，
    // 不能让同一发直线弹在飞行期间累计成一列自机狙。
    struct Sight { Point origin; double offset; };
    std::vector<Sight> fan;
    std::deque<Point> poses;
    int directWaves = 0, fanWaves = 0;
    void begin(Point p) {
        poses.push_front(p);
        if (poses.size()>16) poses.pop_back();
        fan.clear();
    }
    void detect(int tick, Point origin, Point v, bool launch) {
        double speed=std::hypot(v.x,v.y);
        if (speed < .4 || speed > 20 || v.y > -.35*speed) return;
        const int limit=launch?int(poses.size()):1;
        for(int i=0;i<limit;++i) {
            auto p=poses[i];
            double x=p.x-origin.x,y=p.y-origin.y;
            const double along=(x*v.x+y*v.y)/speed;
            if(along<60)continue;
            double offset=(x*v.y-y*v.x)/speed;
            if(std::abs(offset)<.08) {
                note(tick,p,origin,v);
                return;
            }
            // 不同出发位置朝同一自机方向施加相同偏角，是错开正中的扇弹。
            // 归一化叉积比较角度，完全不依赖扇形路数、颜色或脚本编号。
            if (i || std::abs(offset)>.48*along || fan.size()>=96)continue;
            const double slope=offset/along;
            for(const auto &other:fan) {
                if (std::abs(other.offset-slope)>.00015 ||
                    std::hypot(other.origin.x-origin.x,other.origin.y-origin.y)<8) continue;
                accept(tick,p,origin,v,true);
                return;
            }
            fan.push_back({origin,slope});
        }
    }
    void note(int tick, Point player, Point origin, Point v) {
        const double speed = std::hypot(v.x, v.y);
        if (speed < .4 || speed > 20 || v.y > -.35*speed) return;
        double dx=player.x-origin.x,dy=player.y-origin.y;
        if (dx*v.x+dy*v.y < 60*speed || std::abs(dx*v.y-dy*v.x)>speed*.7) return;
        accept(tick,player,origin,v,false);
    }
    void accept(int tick, Point player, Point origin, Point v, bool offset) {
        if (!shots.empty()) {
            int dt=tick-shots.back().tick;
            if (dt==0) return;
            if (dt>60 || (interval && dt>std::max(15,3*interval))) shots.clear();
            else {
                interval=interval?std::max(1,(interval*3+dt+2)/4):dt;
                if(std::abs(player.x-anchor.x)>6) {
                    if(!direction)direction=player.x>anchor.x?1:-1;
                    followed=tick;
                    anchor=player;
                }
            }
        }
        if (shots.empty()) {
            interval=direction=until=cooldown=0;
            followed=-10000;
            anchor=player;
        }
        if (offset) ++fanWaves;
        else ++directWaves;
        shots.push_back({origin,v,tick});
        while(shots.size()>64 || tick-shots.front().tick>180)shots.pop_front();
    }
    bool active(int tick) const {
        return direction && shots.size() >= 6 && tick - shots.back().tick <= 2 * interval + 2 &&
               tick - followed <= std::max(180, interval * 4);
    }
};

// 两个可见的出弹位置持续相向移动时，交会处会在反应窗口内突然出现密集新弹。
// 只标记交会附近的不确定性，不猜下一颗弹的出生时间或转向。
struct ConvergingFronts {
    struct Pair {
        Point mid, axis;
        double half;
        int tick;
    };
    Point left{}, right{}, center{}, axis{};
    std::deque<Pair> samples;
    int births = 0, until = -1, warnings = 0;
    void note(Point p) {
        if (std::abs(p.x) > 192 || std::abs(p.y) > 224)
            return;
        if (++births == 1)
            left = p;
        else if (births == 2)
            right = p;
    }
    void finish(int tick) {
        int n = births;
        births = 0;
        if (n != 2)
            return;
        double dx = right.x - left.x, dy = right.y - left.y, d = std::hypot(dx, dy);
        if (d < 8)
            return;
        Pair now{{(left.x + right.x) / 2, (left.y + right.y) / 2}, {dx / d, dy / d}, d / 2, tick};
        if (!samples.empty()) {
            const auto &last = samples.back();
            if (tick - last.tick > 4 || now.half >= last.half ||
                std::hypot(now.mid.x - last.mid.x, now.mid.y - last.mid.y) > 4 ||
                std::abs(now.axis.x * last.axis.x + now.axis.y * last.axis.y) < .98)
                samples.clear();
        }
        samples.push_back(now);
        if (samples.size() < 6)
            return;
        const auto &first = samples.front();
        double speed = (first.half - now.half) / (tick - first.tick);
        samples.pop_front();
        if (speed < 1 || now.half > speed * 36)
            return;
        center = now.mid;
        axis = now.axis;
        until = tick + int(std::round(now.half / speed)) + 12;
        ++warnings;
    }
    int cost(double x, double y, int tick) const {
        if (until < 0 || tick > until)
            return 0;
        double dx = x - center.x, dy = y - center.y;
        double along = std::abs(dx * axis.x + dy * axis.y), side = std::abs(dx * axis.y - dy * axis.x);
        return int(std::round(160 * std::max(0., 1 - along / 64) * std::max(0., 1 - side / 224)));
    }
};

// 某些宽光束先显示移动的载体，停下片刻后才出现伤害矩形。只在同一对象实际
// 亮起后记住它的行程、长宽和等待时间。相似的后续载体只提供软预警。
struct BeamPreparation {
    struct Marker {
        Point origin, point;
        int last = -1, still = 0;
        bool fired;
    };
    struct Profile {
        double length = 0, width = 0;
        int wait = 0;
        double sweep = 0;
    } profile;
    int watching = -1, lastActive = -1;
    double lastAngle = 0, turn = 0;
    std::map<int, Marker> markers;
    struct Zone {
        Point center, direction;
        double length, width;
        int remaining;
        double until = 0;
    };
    std::vector<Zone> zones;
    int updates = 0;

    void observe(const Row &r, int tick) {
        const double *v = r.v;
        if (v[12] != 2 || v[11] != 0 || v[2] != 0 || v[3] > 2)
            return;
        Point at{v[4], v[5]};
        auto &m = markers[int(v[1])];
        if (m.last != tick - 1 || !tick)
            m = {at, at, tick, 0, false};
        else {
            m.still = std::hypot(at.x - m.point.x, at.y - m.point.y) < .1 ? m.still + 1 : 0;
            m.point = at;
            m.last = tick;
        }
    }

    void activate(const Row &r, int tick) {
        const double *v = r.v;
        auto it = markers.find(int(v[1]));
        if (it == markers.end() || v[11] != 1 || v[12] != 1 || v[3] != 11)
            return;
        auto &m = it->second;
        if (watching == int(v[1]) && tick == lastActive + 1) {
            double step = std::abs(std::remainder(v[8] - lastAngle, 360.));
            // 对上一束光实际扫过的角距留出余量。双向都按软费用估算。
            if (step < 5)
                turn = std::min(60., turn + step);
            profile.sweep = std::max(profile.sweep, std::sin(turn * pi / 180));
            lastAngle = v[8];
            lastActive = tick;
        }
        if (m.fired || m.last != tick - 1)
            return;
        m.fired = true;
        double dx = m.point.x - m.origin.x, dy = m.point.y - m.origin.y;
        if (m.still < 6 || v[6] <= 0 || v[7] <= 0 || std::abs(std::hypot(dx, dy) - v[6]) > 3 ||
            std::hypot(m.point.x - v[4], m.point.y - v[5]) > 6)
            return;
        double angle = v[8] * pi / 180;
        if (std::abs(dx * std::sin(angle) - dy * std::cos(angle)) > 6)
            return;
        if (std::abs(profile.width - v[7]) > 1 || std::abs(profile.length - v[6]) > 1)
            profile.sweep = 0;
        profile.length = v[6];
        profile.width = v[7];
        profile.wait = m.still;
        watching = int(v[1]);
        lastActive = tick;
        lastAngle = v[8];
        turn = 0;
    }

    void finish(int tick) {
        zones.clear();
        for (auto it = markers.begin(); it != markers.end();) {
            const auto &m = it->second;
            if (m.last != tick) {
                it = markers.erase(it);
                continue;
            }
            ++it;
            if (!profile.wait || m.still < 2 || m.still > profile.wait || m.fired)
                continue;
            double dx = m.point.x - m.origin.x, dy = m.point.y - m.origin.y;
            double length = std::hypot(dx, dy);
            if (length <= 0 || std::abs(length - profile.length) > 3)
                continue;
            bool duplicate = std::any_of(zones.begin(), zones.end(), [&](const Zone &z) {
                return std::hypot(z.center.x - m.point.x, z.center.y - m.point.y) < 1;
            });
            if (!duplicate)
                zones.push_back(
                    {m.point, {dx / length, dy / length}, profile.length, profile.width, profile.wait - m.still});
        }
    }
};

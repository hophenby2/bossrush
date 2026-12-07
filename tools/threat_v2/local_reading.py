"""只用自机附近的实测速度方向衡量角度散布；不读取出生位置或发射器。"""
import numpy as np


def angular_spread_degrees(velocities):
    velocities = np.asarray(velocities, dtype=float).reshape(-1, 2)
    speed = np.linalg.norm(velocities, axis=1)
    moving = speed > 1e-6
    if not np.any(moving):
        return None
    unit = velocities[moving] / speed[moving, None]
    resultant = float(np.clip(np.linalg.norm(unit.mean(axis=0)), 0, 1))
    # 圆周标准差：同向为0；跨越±180度不产生虚假的巨大角差。
    return float(np.degrees(np.sqrt(-2 * np.log(max(resultant, 1e-12)))))


def local_direction_spread(rows, x, y, reach):
    if not len(rows):
        return None
    # 旧轨迹输入只含已激活弹体；kind=1为激光，不把激光中点运动误当普通来弹方向。
    surface = np.hypot(rows[:, 2] - x, rows[:, 3] - y) - rows[:, 4]
    selected = (rows[:, 7] == 0) & (surface <= reach)
    return angular_spread_degrees(rows[selected, 10:12])

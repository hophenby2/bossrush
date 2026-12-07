import unittest
import numpy as np
from local_reading import angular_spread_degrees, local_direction_spread


class LocalReadingTests(unittest.TestCase):
    def test_wrap_and_rotation(self):
        def vectors(angles):
            return np.column_stack((np.cos(np.radians(angles)), np.sin(np.radians(angles))))
        a = angular_spread_degrees(vectors([179, -179]))
        b = angular_spread_degrees(vectors([-1, 1]))
        self.assertAlmostEqual(a, b)
        self.assertAlmostEqual(a, 1, places=3)

    def test_same_direction_and_speed_scale(self):
        self.assertAlmostEqual(angular_spread_degrees([[1, 0], [9, 0]]), 0)
        self.assertGreater(angular_spread_degrees([[1, 0], [0, 1]]), 40)

    def test_remote_bullets_do_not_contribute(self):
        def row(x, y, vx, vy):
            return [1, 1, x, y, 2, 2, 0, 0, 1, 1, vx, vy, 1]
        near = np.array([row(0, -170, 0, -2), row(8, -170, 0, -4)])
        remote = np.array([row(-150, 100, 2, 0), row(150, 100, -2, 0)])
        self.assertEqual(local_direction_spread(near, 0, -176, 32),
                         local_direction_spread(np.concatenate([near, remote]), 0, -176, 32))

    def test_stationary_is_unmeasured_not_an_invented_direction(self):
        self.assertIsNone(angular_spread_degrees([[0, 0], [0, 0]]))


if __name__ == '__main__':
    unittest.main()

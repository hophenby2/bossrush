"""固定弹场及反事实归因的时间、空间边界。"""

import tempfile
import unittest
from pathlib import Path

import numpy as np
from compare_fields import evaluate, field_index, observe, overlap, sections
from explain_contacts import onset_history


class FieldTests(unittest.TestCase):
    def test_input_and_geometry(self):
        source = np.zeros((3, 20))
        source[:, 1] = [7, 9, 8]
        source[:, 3] = [2, 3, 2]
        source[:, 6:8] = [2, 3]
        source[:, 11] = 1
        source[:, 12] = [0, 1, 4]
        source[0, 14:17] = [4, 5, 1]
        first = observe(source, [], 8, [0.825, 0.825])
        self.assertEqual(len(first), 2)
        self.assertEqual(first[1, 3], 11)
        self.assertEqual(first[0, 16], 0)
        self.assertEqual(first[0, 6], 2.825)
        source[0, 4:6] = [1, 2]
        second = observe(source, first, 8, [0.825, 0.825])
        np.testing.assert_equal(second[0, 14:17], [1, 2, 1])
        source[0, 1] += 1
        self.assertEqual(observe(source, first, 8, [0.825, 0.825])[0, 16], 0)
        np.testing.assert_equal(source[0, 14:17], [4, 5, 1])

    def test_preview_motion_is_not_contact(self):
        rows = np.zeros((1, 20))
        rows[0, [1, 3, 6, 7]] = [12, 2, 3, 3]
        first = observe(rows, [], 8, [1, 1])
        rows[0, 4] += 1
        preview = observe(rows, first, 8, [1, 1])
        np.testing.assert_equal(preview[0, [11, 14, 15, 16]], [0, 1, 0, 1])
        rows[0, 11] = 1
        live = observe(rows, preview, 8, [1, 1])
        geom = [r[r[:, 11] == 1] for r in (first, preview, live)]
        _, hit, _ = evaluate(geom, np.zeros((3, 2)), np.ones(3, bool))
        self.assertEqual(hit.tolist(), [2])

    def test_reaction_boundary_and_consecutive_contact(self):
        frames = [np.zeros((1, 20)) for _ in range(20)]
        for t, rows in enumerate(frames):
            rows[0, [1, 3, 11]] = [12, 2, int(t >= 13)]
        hits = np.zeros((3, 24))
        hits[:, 0] = [13, 14, 17]
        hits[:, [5, 7]] = [12, 2]
        a, b = onset_history(frames, hits)
        self.assertEqual((a["status"], b["status"]), ("one_frame", "tracked"))
        self.assertTrue(a["preview"])
        frames[0] = np.zeros((0, 20))
        self.assertEqual(next(onset_history(frames, hits))["status"], "late")
        frames[13][0, 11] = 0
        with self.assertRaises(ValueError):
            list(onset_history(frames, hits))

    def test_cancelled_sprite_is_not_a_preview(self):
        rows = np.zeros((3, 20))
        rows[:, 1] = [11, 12, 13]
        rows[:, 3] = 2
        rows[:, 9] = [1, 2, 3]
        rows[0, 11] = 1
        observed = observe(rows, [], 10, [1, 1])
        np.testing.assert_equal(observed[:, 1], [11, 12])
        np.testing.assert_equal(observed[:, 11], [1, 0])

    def test_beam_rotation(self):
        r = np.zeros((1, 20))
        r[0, 3] = 11
        r[0, 6:9] = [20, 2, 90]
        np.testing.assert_equal(overlap(r, np.array([[0, 19], [3, 0]])), [True, False])

    def test_hold_is_offline_and_excludes_immunity(self):
        pos = np.zeros((46, 2))
        pos[6:, 0] = 10
        frames = [np.empty((0, 20)) for _ in pos]
        frames[35] = np.zeros((1, 20))
        frames[35][0, [3, 6, 7]] = [2, 1, 1]
        mask = np.ones(len(pos), bool)
        report, hit, pressure = evaluate(frames, pos, mask)
        self.assertEqual(hit.size, 0)
        self.assertEqual(report["tested"], 1)
        self.assertEqual(pressure.tolist(), [5])
        mask[20] = False
        self.assertEqual(evaluate(frames, pos, mask)[0]["tested"], 0)
        mask[:] = True
        frames[35], frames[36] = frames[36], frames[35]
        self.assertEqual(evaluate(frames, pos, mask)[0]["pressure"], 0)

    def test_spells_and_stages(self):
        trace = [dict(stage=s, spell=1, flags=f) for s, f in [(1, 0), (1, 1), (1, 3), (2, 1)]]
        self.assertEqual(list(sections(trace)), [(0, 1, (1, None)), (1, 3, (1, 1)), (3, 4, (2, 1))])
        self.assertEqual(list(sections([])), [])

    def test_frame_directory(self):
        with tempfile.TemporaryDirectory() as folder:
            d = Path(folder)
            frames = [dict(stage=1, counter=t, x=0, y=20) for t in [1, 2]]
            (d / "native-scene-frames.tsv").write_text("header\n1 1 0 0 20 1 1\n1 2 0 0 20 1 1\n")
            p = d / "native-scene.f64"
            np.array([1, 0, 20, 0, 2, 0, 20, 0], dtype="<f8").tofile(p)
            field_index(d, frames)
            frames[0]["x"] = 3
            with self.assertRaises(ValueError):
                field_index(d, frames)
            p.write_bytes(p.read_bytes()[:-8])
            with self.assertRaises(ValueError):
                field_index(d, frames)


if __name__ == "__main__":
    unittest.main()

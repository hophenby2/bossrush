import unittest
from score_refuge import event_weight


class ScoreTests(unittest.TestCase):
    def test_event_modifiers_are_bounded(self):
        for gap in [0,.5,3,12,1000]:
            for u in [0,10,28,1000]:
                for warning in [0,12,36,1000]:
                    for delay in [0,3,12]:
                        event={'actual_gap':gap,'U':u,'depart':0,'arrive':3,
                               'warning':warning,'delay_tolerance':delay}
                        self.assertGreaterEqual(event_weight(event),1)
                        self.assertLessEqual(event_weight(event),12)

    def test_time_window_and_gap_are_secondary(self):
        base={'actual_gap':12,'U':0,'depart':0,'arrive':3,'warning':120,'delay_tolerance':12}
        self.assertGreater(event_weight({**base,'warning':18}),event_weight(base))
        self.assertGreater(event_weight({**base,'actual_gap':1}),event_weight(base))
        self.assertGreater(event_weight({**base,'delay_tolerance':0}),event_weight(base))

    def test_no_speed_or_source_scatter_field(self):
        event={'actual_gap':12,'U':0,'depart':0,'arrive':3,'warning':120,'delay_tolerance':12}
        self.assertEqual(event_weight(event),event_weight({**event,'speed':10000,'source_scatter':1e30}))

    def test_stream_label_alone_cannot_discount_difficulty(self):
        base={'actual_gap':24,'U':0,'depart':0,'arrive':3,'warning':120,'delay_tolerance':12}
        self.assertEqual(event_weight({**base,'stream_selection':1}),event_weight(base))
        self.assertEqual(event_weight({**base,'stream_selection':0}),event_weight(base))


if __name__=='__main__':unittest.main()

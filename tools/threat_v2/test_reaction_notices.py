import unittest
from score_refuge import classify_reaction_notices


class ReactionNoticeTests(unittest.TestCase):
    def notice(self, reason=2, life=15, reaction=0, frame=47, visible=0):
        return dict(reason=reason,life=life,reaction=reaction,frame=frame,visible=visible)

    def test_far_horizon_search_failure_is_recorded_separately(self):
        rows=[self.notice(frame=47+i,life=15-i) for i in range(4)]
        urgent,forecast=classify_reaction_notices(rows)
        self.assertEqual(urgent,[])
        self.assertEqual(forecast,rows)

    def test_short_or_unserved_warning_is_still_a_failure(self):
        for notice in [self.notice(life=11),self.notice(reaction=12),self.notice(frame=5),self.notice(visible=-1)]:
            urgent,forecast=classify_reaction_notices([notice])
            self.assertEqual(urgent,[notice])
            self.assertEqual(forecast,[])

    def test_contact_and_interrupted_input_cannot_be_hidden(self):
        for reason in [1,3]:
            notice=self.notice(reason=reason)
            self.assertEqual(classify_reaction_notices([notice]),([notice],[]))
        with self.assertRaises(AssertionError):
            classify_reaction_notices([self.notice(reason=4)])


if __name__=='__main__':unittest.main()

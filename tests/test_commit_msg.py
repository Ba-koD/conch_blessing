"""The commit-msg hook's checker (.githooks/check_commit_msg.py, docs/rules/release.md)."""
import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('check_commit_msg', ROOT / '.githooks' / 'check_commit_msg.py')
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)

GOOD = "Feat: Stack Job's Blessing copies\n\n- 욥의 축복 소지 개수만큼 배수 적용\n- 회귀 직전 슬로모션 5초 연장\n"


class CommitMsgTests(unittest.TestCase):
    def test_a_conforming_message_passes(self):
        self.assertEqual(check.problems(GOOD), [])

    def test_nouns_that_end_like_verbs_pass(self):
        msg = "Feat: Gate Severed Oath by gauge X\n\n- 게이지 조건 포함\n- 필요\n- 결함\n"
        self.assertEqual(check.problems(msg), [])

    def test_git_comments_and_scissors_are_ignored(self):
        msg = GOOD + "# Please enter the commit message\n" + check.SCISSORS + "\ndiff --git\n"
        self.assertEqual(check.problems(msg), [])

    def test_merge_and_autosquash_messages_are_left_alone(self):
        for msg in ("Merge branch 'dev'", "fixup! Feat: Something", "squash! x"):
            self.assertEqual(check.problems(msg), [], msg)

    def assertRejects(self, msg, fragment):
        found = check.problems(msg)
        self.assertTrue(any(fragment in p for p in found), (msg, found))

    def test_title_rules(self):
        self.assertRejects("feat: Stack Job's Blessing copies\n\n- 추가\n", 'title must be')
        self.assertRejects("Update: Stack Job's Blessing copies\n\n- 추가\n", 'title must be')
        self.assertRejects("Feat: Short title\n\n- 추가\n", '25-30 characters')
        self.assertRejects("Feat: A title that is far too long to pass\n\n- 추가\n", '25-30 characters')
        self.assertRejects("Feat: stack Job's Blessing copies\n\n- 추가\n", 'capital')
        self.assertRejects("Feat: Stack Job's Blessing copy.\n\n- 추가\n", 'period')
        self.assertRejects("Feat: 욥의 축복 중첩 적용과 슬로모션 연장 추가함\n\n- 추가\n", 'English')

    def test_body_rules(self):
        title = "Feat: Stack Job's Blessing copies\n"
        self.assertRejects(title + "- 추가\n", 'blank line')
        self.assertRejects(title + "\n", 'blank line')
        self.assertRejects(title + "\n- 추가\n\n- 수정\n", 'no blank lines')
        self.assertRejects(title + "\n* 추가\n", 'starts with "- "')
        self.assertRejects(title + "\n- Add stacking\n", 'Korean')
        for verb in ('추가함', '수정됨', '추가했습니다', '고쳤어요', '추가했다', '반영.'):
            self.assertRejects(title + f"\n- 중첩 {verb}\n", 'end with a noun')

    def test_ai_markers_and_trailers_are_rejected(self):
        for trailer in ('Co-Authored-By: Someone <a@b.c>', 'Co-authored-by: x', '- Claude가 작성한 수정',
                        'Generated with a tool', '- Codex 도움 반영'):
            self.assertRejects(GOOD + trailer + "\n", 'AI markers')


if __name__ == '__main__':
    unittest.main()

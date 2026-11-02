"""One bounded, fully synthetic ownership/race fixture; no live adapter imports."""
import importlib.util
from itertools import combinations
from pathlib import Path
import sys
import unittest

ROOT=Path(__file__).resolve().parents[1]
path=ROOT/'archive/overnight/architecture-confidence/image-coordination-002/reference_policy.py'
spec=importlib.util.spec_from_file_location('image_coordination_reference',path)
ref=importlib.util.module_from_spec(spec);sys.modules[spec.name]=ref;spec.loader.exec_module(ref)


class CoordinationContract(unittest.TestCase):
    def setUp(self):
        self.image=ref.Owner('image','image-nonce')
        self.guard=ref.Owner('guard','guard-nonce')
        self.proof=ref.ExitProof(self.image.nonce,'pid10:creation100',True)
    def running_image(self):
        p=ref.Policy();p.acquire(self.image);p.prepare(self.image);p.start_image(self.image,self.proof.child_birth);return p
    def test_all_20_cooperative_interleavings_exclude_overlap(self):
        checked=0
        for image_positions in combinations(range(6),3):
            p=ref.Policy();granted={'image':False,'guard':False};step={'image':0,'guard':0}
            for i in range(6):
                role='image' if i in image_positions else 'guard';owner=self.image if role=='image' else self.guard
                stage=step[role];step[role]+=1
                try:
                    if stage==0:p.acquire(owner);granted[role]=True
                    elif not granted[role]:continue
                    elif stage==1:
                        p.prepare(owner)
                        if role=='image':p.start_image(owner,self.proof.child_birth)
                        else:p.start_guard_load(owner)
                    elif role=='image':p.finish_image(owner,self.proof)
                    else:p.finish_guard(owner,True)
                except ref.Refused:
                    if p.lease==owner and p.intent is None:p.release_unlaunched(owner)
                    granted[role]=False
                self.assertFalse(p.image_active and p.residents, image_positions)
            checked+=1
        self.assertEqual(checked,20)
    def test_prelock_snapshot_is_not_admission(self):
        p=ref.Policy();self.assertFalse(p.residents)
        p.acquire(self.guard);p.prepare(self.guard);p.start_guard_load(self.guard);p.finish_guard(self.guard,True)
        p.acquire(self.image)
        with self.assertRaises(ref.Refused):p.prepare(self.image)
        self.assertEqual(p.residents,('qwen3-14b',))
    def test_incumbent_unrelated_embedding_and_busy_residents_are_preserved(self):
        for residents in [('qwen3-14b',),('unrelated',),('embedding',),('busy-unrelated',)]:
            p=ref.Policy(residents);p.acquire(self.image)
            with self.assertRaises(ref.Refused):p.prepare(self.image)
            self.assertEqual(p.residents,residents);self.assertFalse(p.events)
    def test_other_owner_cannot_start_release_or_finish(self):
        p=self.running_image();wrong=ref.Owner('image','other-nonce')
        for call in [lambda:p.start_image(wrong,'pid11:birth1'),lambda:p.finish_image(wrong,self.proof),lambda:p.crash(wrong),lambda:p.release_unlaunched(wrong)]:
            with self.assertRaises(ref.Refused):call()
        self.assertEqual(p.lease,self.image);self.assertTrue(p.image_active)
    def test_parent_death_does_not_prove_child_exit(self):
        p=self.running_image();p.crash(self.image)
        with self.assertRaises(ref.Refused):p.acquire(self.guard)
        with self.assertRaises(ref.Refused):p.reconcile_image(self.image,ref.ExitProof(self.image.nonce,self.proof.child_birth,False))
        self.assertTrue(p.image_active);self.assertIsNotNone(p.intent)
    def test_pid_reuse_or_wrong_nonce_does_not_clear_marker(self):
        p=self.running_image();p.crash(self.image)
        for proof in [None,ref.ExitProof(self.image.nonce,'pid10:creation101',True),ref.ExitProof('other',self.proof.child_birth,True)]:
            with self.assertRaises(ref.Refused):p.reconcile_image(self.image,proof)
        self.assertIsNotNone(p.intent)
    def test_launch_gap_remains_blocked_even_if_parent_disappears(self):
        p=ref.Policy();p.acquire(self.image);p.prepare(self.image);p.crash(self.image)
        with self.assertRaises(ref.Refused):p.acquire(self.guard)
        with self.assertRaises(ref.Refused):p.reconcile_image(self.image,self.proof)
        self.assertEqual(p.intent['phase'],'LAUNCH_INTENT')
    def test_verified_owned_exit_allows_subsequent_guard_recovery(self):
        p=self.running_image();p.crash(self.image);p.reconcile_image(self.image,self.proof)
        p.acquire(self.guard);p.prepare(self.guard);p.start_guard_load(self.guard);p.finish_guard(self.guard,True)
        self.assertEqual(p.residents,('qwen3-14b',));self.assertIsNone(p.intent)
    def test_partial_guard_recovery_retains_marker_and_residency(self):
        p=ref.Policy();p.acquire(self.guard);p.prepare(self.guard);p.start_guard_load(self.guard)
        with self.assertRaises(ref.Refused):p.finish_guard(self.guard,False)
        p.crash(self.guard)
        with self.assertRaises(ref.Refused):p.acquire(self.image)
        self.assertEqual(p.residents,('qwen3-14b',));self.assertEqual(p.intent['phase'],'LOAD_UNVERIFIED')
    def test_duplicate_launch_is_refused(self):
        p=self.running_image()
        with self.assertRaises(ref.Refused):p.start_image(self.image,'pid11:birth200')
        self.assertEqual([e[0] for e in p.events].count('image_start'),1)
    def test_old_guard_must_not_be_treated_as_enrolled(self):
        p=ref.Policy(participants_enrolled=False)
        with self.assertRaises(ref.Refused):p.acquire(self.image)
        self.assertFalse(p.events)
    def test_uncoordinated_loader_counterexample_limits_production_claim(self):
        p=self.running_image()
        # Synthetic manual/JIT loader bypasses the contract. This EXPECTED
        # counterexample proves a shared lease alone is insufficient globally.
        p.residents=('foreign-jit-load',)
        self.assertTrue(p.image_active and p.residents)


if __name__=='__main__':unittest.main()

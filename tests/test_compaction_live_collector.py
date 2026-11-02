import importlib.util
import sys
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[1]
if str(ROOT / 'scripts') not in sys.path:
    sys.path.insert(0, str(ROOT / 'scripts'))
spec=importlib.util.spec_from_file_location('live_compaction_collector',ROOT/'archive/overnight/architecture-confidence/evidence/s2-compaction-live-011/collector.py')
c=importlib.util.module_from_spec(spec);spec.loader.exec_module(c)


class CollectorControls(unittest.TestCase):
    def test_nonempty_next_cursor_can_end_in_empty_page(self):
        pages={None:{'data':[{'id':'first'}],'cursor':{'next':'boundary'}},
               'boundary':{'data':[],'cursor':{}}}
        self.assertEqual(c.projected_messages(pages.__getitem__),[{'id':'first'}])
    def test_pagination_collects_next_page_and_rejects_cycle(self):
        pages={None:{'data':[{'id':'first'}],'cursor':{'next':'b'}},
               'b':{'data':[{'id':'second'}],'cursor':{}}}
        self.assertEqual(len(c.projected_messages(pages.__getitem__)),2)
        pages['b']['cursor']['next']='b'
        with self.assertRaises(ValueError):c.projected_messages(pages.__getitem__)
    def test_no_cloud_or_unbounded_payload_reaches_gateway(self):
        for body in ({'model':'cloud-model'},{'model':'vibe-fast','tools':[{}]},
                     {'model':'vibe-fast','messages':[{'content':'x'*8193}]}):
            with self.assertRaises(ValueError):c.check_payload(body)
        self.assertEqual(c.check_payload({'model':'vibe-fast','max_tokens':9999})['max_tokens'],512)
    def test_raw_native_receipt_must_complete_without_tools(self):
        good={'type':'assistant','model':c.MODEL,'finish':'stop','content':[{'type':'text','text':c.SENTINEL}]}
        self.assertEqual(c.text_of(good),c.SENTINEL)
        for field,value in [('model',{}),('finish','length'),('content',[{'type':'tool'}])]:
            with self.assertRaises(ValueError):c.text_of(dict(good,**{field:value}))


if __name__=='__main__':unittest.main()

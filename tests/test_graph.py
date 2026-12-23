"""Public snapshots must be portable, fail closed, and leave the local graph alone."""
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'spec/scripts'))
import graph


class PublishTest(unittest.TestCase):
    def test_seed_roundtrip_and_stale_document(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            with patch.object(graph, 'ROOT', root):
                path = str(root/'README.md')
                sem = dict(nodes=[dict(source_file=path)], edges=[], hyperedges=[], coverage={path: 4})
                hashes = {'README.md': 'original', 'run.sh': 'code'}
                seed = graph.portable(sem, hashes)
                self.assertNotIn(tmp, json.dumps(seed))
                self.assertEqual(graph.restore(seed, hashes, {path}), sem)
                with self.assertRaises(ValueError):
                    graph.restore(seed, {'README.md': 'changed'}, {path})

    def test_public_view(self):
        page = """<head></head><div id="sidebar">
<div style="padding:8px 12px;font-size:11px;line-height:1.55">快照</div><div id="info-content">
a.href='../'+file.split('/').map(encodeURIComponent).join('/');"""
        rev = 'a' * 40
        result = graph.public_view(page, 'graph.html', rev)
        self.assertIn('/blob/' + rev + '/', result)
        self.assertIn('spec-graph.html', result)
        self.assertIn('name="viewport"', result)
        self.assertNotIn(str(graph.ROOT), result)
        with self.assertRaises(ValueError):
            graph.public_view(page + str(graph.ROOT), 'graph.html', rev)


if __name__ == '__main__':
    unittest.main()

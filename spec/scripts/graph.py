"""Local Graphify lifecycle. Run from this checkout; see spec/GRAPHIFY.md."""
import argparse
from collections import defaultdict
from copy import deepcopy
from datetime import datetime, timezone
import fcntl
import hashlib
from importlib.metadata import version
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'graphify-out'
SKIP = ['hermes-agent', 'hermes-agent-classic', 'open-webui', 'runtime', 'state',
        'logs', 'backups', 'img', 'spec/startup.json', 'spec/startup.en.json',
        'docs', 'spec/graph-seed.json',
        'graphify-out', '.graphify-work-*', '.env*']


def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT, text=True).rstrip('\n')


def dump(path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def load(name, default=None):
    p = OUT / name
    return json.loads(p.read_text(encoding='utf-8')) if p.is_file() else default


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def files():
    result = {}
    for name in sorted(git('ls-files', '-co', '--exclude-standard', '-z').split('\0')):
        p = ROOT / name
        if not name or not p.is_file() or any(Path(name).match(m) or m in Path(name).parts for m in SKIP):
            continue
        if p.suffix.lower() not in {'.sh', '.py', '.md'}:
            if name not in {'.gitignore', '.gitattributes', 'LICENSE'}:
                raise ValueError(f'Review new file type: {name}')
            continue
        if p.resolve() != p:
            raise ValueError(f'Not indexing links: {name}')
        result[name] = sha(p)
    return result


def changes(old, now):
    changed = [n for n in now if now[n] != old.get(n)]
    return {'semantic': [str(ROOT/n) for n in changed if n.endswith('.md')],
            'ast': [n for n in changed if not n.endswith('.md')],
            'removed': sorted(old.keys() - now.keys())}


def status(state, delta):
    bad = [n for n, h in state.get('outputs', {}).items()
           if not (OUT/n).is_file() or sha(OUT/n) != h]
    if not (OUT/'graph.json').exists():
        label = 'missing'
    elif not state.get('outputs') or state.get('root') != str(ROOT):
        label = 'unknown'
    elif bad or any(delta.values()) or any((OUT/n).exists() for n in ('needs_update', '.needs_update', 'pending.json')):
        label = 'stale'
    else:
        label = 'fresh'
    print(label, json.dumps(dict(delta, invalid=bad), ensure_ascii=False))
    return int(label != 'fresh')


SEED = ROOT/'spec/graph-seed.json'
REPO = 'https://github.com/a0665x/HermesOpenWebUI_QuicklyLaunch'
VIEWS = ('graph.html', 'spec-graph.html')


def portable(sem, hashes):
    """Only reviewed document evidence and repo-relative paths travel between clones."""
    data = deepcopy(sem)
    data['coverage'] = {str(Path(p).relative_to(ROOT)): n for p, n in sem['coverage'].items()}
    data['hashes'] = {p: hashes[p] for p in data['coverage']}
    for kind in ('nodes', 'edges', 'hyperedges'):
        for row in data[kind]:
            row['source_file'] = str(Path(row['source_file']).relative_to(ROOT))
    check_public(json.dumps(data, ensure_ascii=False))
    return data


def restore(seed, hashes, needed):
    data = {'coverage': {}}
    for path in needed:
        rel = str(Path(path).relative_to(ROOT))
        if rel not in hashes or seed['hashes'].get(rel) != hashes[rel]:
            raise ValueError(f'Review Markdown before rebuilding: {rel}')
        data['coverage'][path] = seed['coverage'][rel]
    for kind in ('nodes', 'edges', 'hyperedges'):
        data[kind] = [dict(row, source_file=str(ROOT/row['source_file'])) for row in seed[kind]
                      if str(ROOT/row['source_file']) in needed]
    return data


def check_public(text):
    if str(ROOT) in text or re.search(r'/(?:home|Users)/|file:/{2}|[\w-]\.ts\.net\b|github_pat_|gh[pousr]_[\w]{25,}|-----BEGIN [A-Z ]*PRIVATE KEY', text):
        raise ValueError('Review private content before export')


def public_view(html, name, rev):
    """Adapt the validated local view without changing its data or local links."""
    other, label = ('spec-graph.html', 'Spec Graph') if name == 'graph.html' else ('graph.html', 'Code Graph')
    title = 'Code Graph' if name == 'graph.html' else 'Spec Graph'
    nav = f"""<nav><b>Graphify · {title}</b> <a href="{REPO}/tree/{rev}">快照 {rev[:7]}</a><br>
<a href="{other}">{label}</a> · <a href="./">Archify Live</a> · <a href="{REPO}#readme">README</a></nav>"""
    style = """<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
nav {padding:10px 12px;font-size:12px;line-height:1.8;border-bottom:1px solid var(--border)}
nav a {color:inherit;text-underline-offset:3px} nav b {margin-right:6px}
#info-panel {overflow:auto;overflow-wrap:anywhere;max-height:50vh}
#graph {min-width:0;min-height:0}
@media(max-width:700px){body {height:100dvh;flex-direction:column}
#sidebar {width:100%;height:55%;overflow:auto;border-left:none;border-top:1px solid var(--border)}
#sidebar>* {flex:none} #legend-wrap {overflow:visible} #info-panel {max-height:none}}
</style>"""
    local = "a.href='../'+file.split('/').map(encodeURIComponent).join('/');"
    link = (f"a.href='{REPO}/blob/{rev}/'+file.split('/').map(encodeURIComponent).join('/')"
            r"+(line?.match(/^L\d+/)?.[0] ? '#'+line.match(/^L\d+/)[0] : '');")
    html, count = re.subn(r'<div style="padding:8px 12px;font-size:11px;line-height:1.55">[^\n]*?</div>(?=<div id="info-content">)', '', html)
    if count != 1 or html.count(local) != 1 or html.count('<div id="sidebar">') != 1:
        raise ValueError('Review changed Graphify viewer template')
    html = html.replace(local, link).replace('</head>', style + '</head>', 1)
    html = html.replace('<div id="sidebar">', '<div id="sidebar">' + nav, 1)
    check_public(html)
    return html


def release(action, state, now, delta):
    if status(state, delta):
        raise ValueError('Rebuild the local index first')
    tracked = set(git('ls-files', '-z').split('\0'))
    if now.keys() - tracked:
        raise ValueError('Review and stage all source documents first')
    seed = portable(load('semantic.json'), now)
    if SEED.is_symlink():
        raise ValueError('Expected a regular seed file')
    if action == 'seed':
        dump(SEED, seed)
        return
    rev = git('rev-parse', 'HEAD')
    if git('status', '--porcelain') or json.loads(SEED.read_text(encoding='utf-8')) != seed:
        raise ValueError('Commit the reviewed sources and matching seed first')
    target = ROOT/'docs'
    if target.is_symlink() or any((target/name).is_symlink() for name in VIEWS):
        raise ValueError('Expected regular Pages outputs')
    pages = {name: public_view((OUT/name).read_text(encoding='utf-8'), name, rev) for name in VIEWS}
    for name, text in pages.items():
        (target/name).write_text(text, encoding='utf-8')
    print('Review docs/graph.html and docs/spec-graph.html before publishing', rev)


def semantic(now, delta):
    previous = load('semantic.json', {'coverage': {}})
    needed = set(delta['semantic'])
    new = load('incoming.json', {}) if needed else {}
    if needed and not (OUT/'incoming.json').exists() and SEED.is_file():
        new = restore(json.loads(SEED.read_text(encoding='utf-8')), now, needed)
    if set(new.get('coverage', {})) != needed:
        raise ValueError('Read pending documents and supply complete incoming.json coverage')
    coverage = {str(ROOT/f): len((ROOT/f).read_text(encoding='utf-8').splitlines())
                for f in now if f.endswith('.md')}
    fragment = {'coverage': coverage}
    for f, lines in coverage.items():
        if not lines or (new if f in needed else previous)['coverage'].get(f) != lines:
            raise ValueError(f'Incomplete reading: {f}')
    for kind in ('nodes', 'edges', 'hyperedges'):
        for item in previous.get(kind, []):
            item['source_file'] = str(ROOT / item['source_file'])
        fragment[kind] = [x for x in previous.get(kind, [])
                          if x['source_file'] in coverage and x['source_file'] not in needed]
        for item in new.get(kind, []):
            if item['source_file'] not in needed:
                raise ValueError('Source outside pending scope')
            fragment[kind].append(item)
    if {n['source_file'] for n in fragment['nodes']} != coverage.keys():
        raise ValueError('Missing semantic nodes')
    ids = {n['id'] for n in fragment['nodes']}
    if len(ids) != len(fragment['nodes']):
        raise ValueError('Duplicate concept ID')
    for e in fragment['edges']:
        if not {e['source'], e['target']} <= ids:
            raise ValueError(f'Review cross-document reference: {e}')
    return fragment


def connect(ast, sem):
    """Tie concepts to their pages and literal inline references to AST symbols."""
    pages, symbols = {}, defaultdict(list)
    headings = defaultdict(list)
    for n in ast['nodes']:
        f = n['source_file']
        if n.get('node_kind') == 'page':
            pages[f] = n['id']
        elif n.get('node_kind') == 'heading':
            headings[f].append((int(n['source_location'][1:]), n['id']))
        elif n.get('file_type') == 'code':
            name = f if n['label'] == Path(f).name else n['label'].removesuffix('()')
            symbols[name].append(n['id'])
    links = []

    def link(f, line, target, relation):
        source = max([(i, h) for i, h in headings[f] if i <= line], default=(0, pages[f]))[1]
        links.append(dict(source=source, target=target, relation=relation, source_file=f,
                          source_location=f'L{max(1, line)}', confidence='EXTRACTED',
                          confidence_score=1.0, weight=1.0))

    for n in sem['nodes']:
        f = str(Path(n['source_file']).relative_to(ROOT))
        pos = re.search(r'\d+', str(n.get('source_location')))
        link(f, int(pos[0]) if pos else 0, n['id'], 'contains')
    for f in pages:
        for i, line in enumerate((ROOT/f).read_text(encoding='utf-8').splitlines(), 1):
            for name in re.findall(r'`(?:\./)?([\w./-]+)(?:\(\))?`', line):
                if len(symbols[name]) == 1:
                    link(f, i, symbols[name][0], 'references')
    return {'nodes': ast['nodes'] + sem['nodes'], 'edges': ast['edges'] + sem['edges'] + links,
            'hyperedges': sem['hyperedges']}


def offline(path, view):
    """Embed only the exact vis-network release pinned by Graphify's SRI."""
    import base64
    import urllib.request
    html = path.read_text(encoding='utf-8')
    tag = re.search(r'<script src="(https://unpkg.com/vis-network@[\d.]+/standalone/umd/vis-network.min.js)"\s+integrity="sha384-([^" ]+)"[^>]*></script>', html)
    if not tag:
        raise ValueError('Review Graphify HTML dependency pin')
    asset = OUT/'vis-network.min.js'
    if not asset.is_file():
        with urllib.request.urlopen(tag[1], timeout=25) as response:
            js = response.read()
    else:
        js = asset.read_bytes()
    if base64.b64encode(hashlib.sha384(js).digest()).decode() != tag[2]:
        raise ValueError('vis-network integrity check failed')
    if not asset.is_file():
        asset.write_bytes(js)
    title = '規格與程式' if path.name == 'spec-graph.html' else '專案全圖'
    html = re.sub(r'<title>.*?</title>', f'<title>Hermes QuicklyLaunch ｜ {title}</title>', html)
    html = html.replace('Search nodes...', '搜尋文件、概念或函式…').replace('Click a node to inspect it', '點選節點查看來源與關係')
    html = html.replace('<h3>Node Info</h3>', f'<h3>{title} · 節點資訊</h3>').replace('<h3>Communities</h3>', '<h3>群集</h3>')
    stamp = datetime.now().astimezone().isoformat(timespec='minutes')
    help_text = f'<div style="padding:8px 12px;font-size:11px;line-height:1.55">{title} · 靜態快照<br>{stamp}<br>檢查更新：<code>python3 spec/scripts/graph.py status</code></div>'
    info = {str(k): [d.get('source_file'), d.get('source_location')] for k,d in view.nodes(data=True)}
    edges = [[str(a), str(b), d.get('relation'), d.get('confidence'), d.get('source_file'), d.get('source_location')]
             for a,b,d in view.edges(data=True)]
    extra = r'''<script>
const [refs, evidence] = EVIDENCE;
const renderInfo = showInfo;
showInfo = function(id) {
  renderInfo(id);
  const box = document.getElementById('info-content');
  const [file,line] = refs[id] || [];
  if (file && !file.startsWith('/') && !file.split('/').includes('..')) {
    const a=document.createElement('a'); a.target='_blank'; a.rel='noopener';
    a.href='../'+file.split('/').map(encodeURIComponent).join('/');
    a.textContent=`開啟來源 ${file} ${line||''}`; a.style.color='#72c8ff'; box.prepend(a);
  }
  for (const el of box.querySelectorAll('.neighbor-link')) {
    el.tabIndex=0; const other=el.dataset.nid;
    const e=evidence.find(([a,b])=>(a==id&&b==other)||(b==id&&a==other));
    if(e) {el.title=e.slice(2).filter(Boolean).join(' · ');el.append(' · '+e.slice(2,4).join(' '));}
  }
};
searchInput.setAttribute('aria-label','搜尋文件、概念或函式');
searchInput.addEventListener('input',()=>searchResults.querySelectorAll('.search-item').forEach(e=>e.tabIndex=0));
document.addEventListener('keydown',e=>{
 if(e.key!=='Enter')return;
 if(e.target===searchInput&&searchResults.style.display==='block') searchResults.firstElementChild?.click();
 else if(e.target.matches('.neighbor-link,.search-item'))e.target.click();
});
</script>'''.replace('EVIDENCE', json.dumps([info,edges],ensure_ascii=False).replace('<',r'\u003c'))
    html = html.replace('<div id="info-content">', help_text+'<div id="info-content">')
    html = html.replace('</body>', extra+'\n</body>')
    path.write_text(html.replace(tag[0], '<script>\n'+js.decode()+'\n</script>'), encoding='utf-8')


def export(stage, data, detection, head):
    from graphify.build import build_from_json
    from graphify.cluster import cluster, score_all
    from graphify.analyze import god_nodes, surprising_connections, suggest_questions
    from graphify.report import generate
    from graphify.export import to_json, to_html
    g = build_from_json(data, root=ROOT, dedup=False)
    groups = cluster(g)
    labels = {}
    for k, members in groups.items():
        hubs = sorted(members, key=lambda n: -g.degree(n))
        terms = [g.nodes[n]['label'] for n in hubs if g.nodes[n].get('file_type') in ('concept', 'rationale')]
        labels[k] = ' · '.join((terms or [g.nodes[n]['label'] for n in hubs])[:2])
    report = generate(g, groups, score_all(g, groups), labels, god_nodes(g),
                      surprising_connections(g, groups), detection, {'input': 0, 'output': 0},
                      str(ROOT), suggested_questions=suggest_questions(g, groups, labels), built_at_commit=head)
    report = report.replace('Token cost: 0 input · 0 output', 'Token usage: not metered locally')
    report = report.replace('Built from commit:', 'Working tree based on commit:')
    report = report.replace('Run `git rev-parse HEAD` and compare to check if the graph is stale.',
                            '以 `python3 spec/scripts/graph.py status` 核對工作樹及視圖。')
    report = report.replace('Run `graphify update .` after code changes (no API cost).',
                            '依 `spec/GRAPHIFY.md` 更新程式與文件語意。')
    (stage/'GRAPH_REPORT.md').write_text(report, encoding='utf-8')
    if not to_json(g, groups, str(stage/'graph.json'), community_labels=labels, built_at_commit=head):
        raise ValueError('Graph export failed')
    dump(stage/'.graphify_labels.json', labels)
    # Induced subgraph only: no second extraction or second query index.
    docs = {n for n, a in g.nodes(data=True) if a.get('file_type') != 'code'}
    focus = g.subgraph(docs | {m for n in docs for m in g[n]}).copy()
    for name, view in [('graph.html', g), ('spec-graph.html', focus)]:
        parts = {k: [n for n in members if n in view] for k, members in groups.items()}
        parts = {k: members for k, members in parts.items() if members}
        if not to_html(view, parts, str(stage/name), community_labels={k: labels[k] for k in parts}):
            raise ValueError(f'View failed: {name}')
        offline(stage/name, view)
    return dict(nodes=len(g), edges=g.number_of_edges(), communities=len(groups),
                spec_nodes=len(focus), spec_edges=focus.number_of_edges())


def build(stage, detection, now, delta, old, allow_shrink):
    from graphify.detect import save_manifest
    from graphify.extract import extract
    from graphify.cache import save_semantic_cache
    sem = semantic(now, delta)
    ast = extract([ROOT/n for n in now], root=ROOT, cache_root=OUT, parallel=False)
    # Graphify normalizes its input paths in place. Preserve absolute review keys.
    data = connect(ast, deepcopy(sem))
    head = git('rev-parse', 'HEAD')
    stats = export(stage, data, detection, head)
    if not allow_shrink and (delta['removed'] or stats['nodes'] < old.get('nodes', 0)):
        raise ValueError('Review removals and node count before --allow-shrink')
    save_semantic_cache(sem['nodes'], sem['edges'], sem['hyperedges'], root=ROOT,
                        cache_root=OUT, allowed_source_files=list(sem['coverage']))
    save_manifest(detection['files'], str(stage/'manifest.json'), root=ROOT, kind='both',
                  scan_corpus=[str(ROOT/n) for n in now])
    dump(stage/'semantic.json', sem)
    dump(stage/'.graphify_build.json', {'excludes': SKIP, 'gitignore': True})
    for name, content in [('root', str(ROOT)), ('python', sys.executable)]:
        (stage/('.graphify_'+name)).write_text(content+'\n', encoding='utf-8')
    if files() != now:
        raise ValueError('Sources changed during build; scan again')
    checks = {p.name: sha(p) for p in stage.iterdir() if p.is_file()}
    state = dict(root=str(ROOT), head=head, branch=git('branch', '--show-current'),
                 provider='graphify', graphify=version('graphifyy'), phase='complete',
                 handoff='spec/STATUS.md', guide='spec/PROJECT_MAP.md', history='git log -3 --oneline',
                 validated=['source hashes', 'document coverage', 'semantic endpoints', 'view export'],
                 next_action='Check status and run the query examples in spec/GRAPHIFY.md',
                 built=datetime.now(timezone.utc).isoformat(), sources=now, outputs=checks,
                 phases=['AST', 'semantic', 'merge', 'manifest', 'both views'], **stats)
    dump(stage/'state.json', state)
    for name in [*checks, 'state.json']:
        (stage/name).replace(OUT/name)
    for name in ['needs_update', '.needs_update', 'incoming.json', 'pending.json']:
        (OUT/name).unlink(missing_ok=True)
    print(stats)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['status', 'scan', 'build', 'seed', 'pages'])
    parser.add_argument('--allow-shrink', action='store_true')
    args = parser.parse_args()
    if OUT.is_symlink():
        raise ValueError('Expected local output directory')
    if args.action != 'status':
        OUT.mkdir(exist_ok=True, mode=0o700)
        lock = (OUT/'.lock').open('a')
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    now = files()
    old = load('state.json', {})
    delta = changes(old.get('sources', {}), now)
    if args.action == 'status':
        return status(old, delta)
    if args.action in ('seed', 'pages'):
        return release(args.action, old, now, delta)
    from graphify.detect import detect
    detection = detect(ROOT, extra_excludes=SKIP, cache_root=OUT)
    actual = {str(Path(p).relative_to(ROOT)) for v in detection['files'].values() for p in v}
    if detection['walk_errors'] or actual != now.keys():
        raise ValueError(f'Review detection scope: {actual ^ now.keys()}')
    pending = dict(delta, sources=now)
    recorded = load('pending.json', {})
    matches = all(recorded.get(k) == v for k, v in pending.items())

    def checkpoint(phase, error=None):
        with tempfile.TemporaryDirectory(dir=OUT) as directory:
            path = Path(directory)/'pending.json'
            dump(path, dict(pending, phase=phase, error=error, at=datetime.now(timezone.utc).isoformat()))
            path.replace(OUT/'pending.json')

    if args.action == 'scan':
        if (OUT/'incoming.json').exists() and not matches:
            raise ValueError('Review outdated incoming.json and set it aside before rescanning')
        checkpoint('pending')
        print({k: len(v) for k, v in delta.items()}, '→ graphify-out/pending.json')
        return
    if not matches:
        raise ValueError('Scan the current tree first')
    checkpoint('running')
    try:
        with tempfile.TemporaryDirectory(prefix='.graphify-work-', dir=ROOT) as stage:
            build(Path(stage), detection, now, delta, old, args.allow_shrink)
    except BaseException as exc:
        checkpoint('failed', type(exc).__name__)
        raise


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (ValueError, OSError, KeyError) as error:
        sys.exit(f'unknown / incomplete: {error}')

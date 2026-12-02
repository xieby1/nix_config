"""Verify compact rows reconstruct exactly Git's selected-history parent edges."""
import os
from pathlib import Path
import random
import re
import subprocess
import sys
import tempfile

binary = str(Path(sys.argv[1]).resolve())
ansi = re.compile(r'\x1b\[[0-9;]*m')
with tempfile.TemporaryDirectory(prefix='git-compact-') as tmp:
    repo = Path(tmp)
    env = dict(os.environ, GIT_CONFIG_NOSYSTEM='1', HOME=tmp,
               GIT_AUTHOR_NAME='Test', GIT_AUTHOR_EMAIL='test@example.invalid',
               GIT_COMMITTER_NAME='Test', GIT_COMMITTER_EMAIL='test@example.invalid')
    def git(*args, data=None, ok=True):
        p = subprocess.run([binary, '-C', tmp, '-c', 'core.hooksPath=/dev/null',
                            '-c', 'commit.gpgsign=false', *args], input=data,
                           text=True, capture_output=True, env=env, timeout=30)
        assert (p.returncode == 0) == ok, (args, p.stderr)
        return p.stdout
    git('init', '-q', '-b', 'main')
    tree = git('mktree', data='').strip()
    def commit(name, parents=()):
        args = ['commit-tree', tree]
        for parent in parents: args += ['-p', parent]
        return git(*args, data=name+'\n').strip()
    def check(*args):
        fmt = '%x00%H %P'
        raw = git('log', '--no-patch', '--color=never', '--format=%(graph)'+fmt, *args)
        colored = git('log', '--no-patch', '--color=always', '--format=%(graph)'+fmt, *args)
        assert ansi.sub('',colored) == raw, 'colour changes topology'
        # --graph requests Git's parent rewriting for selected histories.
        expected = {}
        order = []
        for line in git('log','--graph','--no-patch','--format='+fmt,*args).splitlines():
            if '\0' in line:
                fields=line.split('\0')[1].split()
                expected[fields[0]]=set(fields[1:2] if '--first-parent' in args else fields[1:])
                order.append(fields[0])
        original = git('log', '--no-walk=unsorted', '--format=%H %P', '--stdin', data='\n'.join(order))
        merges = {fields[0] for line in original.splitlines() if len(fields := line.split()) > 2}
        shown=set(order)
        pending, found, actual_order = {}, {}, []
        for line in raw.splitlines():
            assert '\0' in line, ('connector-only row', line)
            prefix, fields = line.split('\0')
            oid = fields.split()[0]
            actual_order.append(oid)
            found.setdefault(oid,set())
            prefix = prefix.removesuffix('…')
            nodes = [i//2 for i,c in enumerate(prefix) if c in '●○◆◇-']
            assert len(nodes)==1, ('node count',prefix)
            node=nodes[0]
            symbol = prefix[2*node]
            if symbol != '-': assert (symbol in '●◆') == (oid in merges), ('merge fill', oid, prefix)
            # The node conceals its downward edge. Account for every parent drawn sideways.
            lateral = sum(c in '╭╮┬├┤┼╯' for c in prefix[::2])
            incoming = pending.pop(node,set())
            if prefix[2*node] not in '◆◇':
                for child in incoming: found[child].add(oid)
            for i in range(0,len(prefix),2):
                glyph=prefix[i]; lane=i//2
                if lane == node:
                    if symbol != '-' and len(expected[oid] & shown) > lateral: pending[lane]={oid}
                elif glyph in '╭╮┬├┤┼': pending.setdefault(lane,set()).add(oid)
                elif glyph == '╯':
                    assert lane == node + 1 and prefix[2*node+1] == '─'
                    pending[node] = pending.pop(lane) | {oid}
                elif glyph in '│╪': assert lane in pending, ('orphan lane',prefix,lane)
                elif glyph in ' ○◇-─': pending.pop(lane,None)
                else: raise AssertionError(('unexpected glyph',glyph,prefix))
        assert actual_order==order, 'commit order/count changed'
        for oid in order:
            assert found[oid]==expected[oid]&shown, (oid,found[oid],expected[oid]&shown,raw)
        return raw
    root=commit('root')
    a=commit('a',[root]); b=commit('b',[root]); merge=commit('merge',[a,b])
    git('update-ref','refs/heads/main',merge)
    check('HEAD')
    # Give the common ancestor a parent, as in the four-row git viz example.
    tip = commit('diamond', [commit('left', [a]), commit('right', [a])])
    rows = check(tip, '-4').splitlines()
    glyphs = [line.split('\0')[0] for line in rows]
    assert glyphs == ['●─╮', '│ ○', '○─╯', '○'], glyphs
    legacy = git('log', '--graph', '--format=%x00%h', tip, '-4').splitlines()
    combined = git('log', '--graph', '--format=%x00%h|%(graph)', tip, '-4').splitlines()
    assert [line.rsplit('|', 1)[0] if '\0' in line else line for line in combined] == legacy
    assert [line.rsplit('|', 1)[1] for line in combined if '\0' in line] == glyphs
    placed = git('log', '--format=%(graph)|%H|%(graph)|%(graph)', tip, '-4').splitlines()
    for row, placed_row in zip(rows, placed, strict=True):
        graph, fields = row.split('\0')
        assert placed_row.split('|') == [graph, fields.split()[0], graph, graph]
    assert git('log', '-1', '--format=%%(graph)', tip) == '%(graph)\n'
    assert git('log', '--reverse', '-1', '--format=%%(graph)', tip) == '%(graph)\n'
    # Multiple active lanes, octopus merges, lane reuse and repeated crossings.
    rng=random.Random(42)
    commits=[root,a,b,merge]
    for n in range(70):
        parents=rng.sample(commits,max(1,min(len(commits),rng.choice([1,1,2,3,5]))))
        commits.append(commit('node'+str(n),parents))
    git('update-ref','refs/heads/main',commit('tip',commits[-12:]))
    git('update-ref','refs/heads/unrelated',commit('unrelated'))
    all_rows = check('--all').splitlines()
    limited = git('log','--all','-15','--format=%(graph)%x00%H %P').splitlines()
    assert limited == all_rows[:15]
    check('--first-parent','HEAD')
    check('--boundary',root+'..HEAD'); check('--all','--grep=node[135]')
    # Real file/rename/line histories must use the same rewritten parent graph.
    git('checkout','--orphan','files')
    (repo/'file').write_text('one\ntwo\n')
    git('add','.'); git('commit','-qm','file root')
    (repo/'file').write_text('ONE\ntwo\n')
    git('commit','-qam','edit first')
    git('switch','-qc','file-side')
    (repo/'other').write_text('side\n'); git('add','.'); git('commit','-qm','side')
    git('switch','-q','files')
    (repo/'file').write_text('ONE\nTWO\n'); git('commit','-qam','edit second')
    git('merge','--no-ff','-qm','file merge','file-side')
    git('mv','file','renamed'); git('commit','-qm','rename')
    check('--','renamed'); check('--follow','--','renamed'); check('-L','1,1:renamed')
    (repo/'renamed').write_text('changed at merge\nTWO\n')
    git('add','renamed')
    filtered_merge = git('commit-tree', git('write-tree').strip(), '-p', 'HEAD', '-p', root, '-m', 'edit at merge').strip()
    for args in [('--full-history','--simplify-merges',filtered_merge,'--','renamed'),
                 (filtered_merge,'-L','1,1:renamed')]:
        row = check(*args).splitlines()[0]
        assert row.startswith('●\0'+filtered_merge+' ') and len(row.split()) == 2, row
    git('log','--graph=compact','-1',ok=False)
    git('log','--reverse','--format=%(graph)',ok=False)
    print('PASS: compact rows, reconstructed edges, random DAG, filters, boundaries, renames, -L, colours and option isolation')

#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$root" <<'PY'
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
root = Path(sys.argv[1])
launcher = Path(os.environ.get('PJ_TEST_LAUNCHER', root / 'pj'))
skill = root / '.agents/skills/github-projects'
spec = importlib.util.spec_from_file_location('fixtures', skill / 'tests/test-queue-execute.py')
fixtures = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fixtures)
with tempfile.TemporaryDirectory() as raw:
    tmp = Path(raw)
    (tmp / 'project.md').write_text(fixtures.CONTRACT)
    for name, content in [('gh', fixtures.FAKE_GH), ('projects', fixtures.FAKE_PROJECTS)]:
        path = tmp / name
        path.write_text(content)
        path.chmod(0o755)
    preflight = tmp / 'preflight'
    preflight.write_text('''#!/usr/bin/env bash
[ "$*" = "--capabilities" ] && { echo github-projects/queue-unattended-discovery/v1; exit 0; }
[ "$*" = "--workspace $PJ_WORKSPACE --unattended --repo octo/issues --project projects --subproject example" ] || exit 99
printf 'status\\tready\\ncandidate\\tocto/issues\\t42\\thttps://example.invalid/42\\tprojects\\texample\\t%s\\t%s\\n' "$PJ_WORKSPACE" "$PJ_WORKSPACE/project.md"
''')
    for scenario, expected in [('happy', 0), ('before', 0), ('after', 0),
                               ('needs_agent', 0), ('unsupported', 0),
                               ('conflict', 0), ('no_authority', 0),
                               ('field_fail', 1), ('preservation_fail', 1)]:
        state = tmp / 'state.json'
        state.write_text(json.dumps(fixtures.initial_state(scenario)))
        gh_log, projects_log = tmp / 'gh.log', tmp / 'projects.log'
        gh_log.write_text('')
        projects_log.write_text('')
        env = os.environ | {
            'HOME': str(tmp), 'XDG_CONFIG_HOME': str(tmp / 'config'),
            'PYTHONDONTWRITEBYTECODE': '1',
            'PJ_WORKSPACE': str(tmp), 'PJ_DEFAULT_BACKEND': 'invalid',
            'PJ_QUEUE_PREFLIGHT_SCRIPT': str(preflight),
            'PJ_QUEUE_EXECUTE_SCRIPT': str(skill / 'scripts/queue-execute.py'),
            'PROJECTS_GH_BIN': str(tmp / 'gh'), 'PROJECTS_BIN': str(tmp / 'projects'),
            'QUEUE_STATE': str(state), 'QUEUE_SCENARIO': scenario,
            'GH_WRITE_LOG': str(gh_log), 'PROJECTS_WRITE_LOG': str(projects_log),
        }
        result = subprocess.run(['bash', str(launcher), '-i', '--agent', 'never',
                                 '--repo', 'octo/issues', '--project', 'projects',
                                 '--subproject', 'example'], env=env, text=True, capture_output=True)
        assert result.returncode == expected, (scenario, result.stdout, result.stderr)
        assert 'unattended queue:' in result.stdout, (scenario, result.stdout, result.stderr)
        if scenario in {'before', 'after', 'needs_agent', 'unsupported', 'conflict', 'no_authority'}:
            assert not gh_log.read_text() and not projects_log.read_text(), scenario
            assert json.loads(state.read_text())['queued'], scenario
        assert not (tmp / 'config').exists()
print('pj unattended canonical entry-point tests passed')
PY
PJ_TEST_LAUNCHER="${PJ_TEST_LAUNCHER:-$root/pj}" python3 "$root/.agents/skills/github-projects/tests/test-unattended-discovery.py"

"""Run isolated Vim/Neovim highlighting checks without reading user config."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--compiler', type=Path, help='also check the fixture and repository examples')
parser.add_argument('--examples', type=Path, help='compiler examples directory when installed outside the repository')
args = parser.parse_args()
runtime = Path(__file__).resolve().parents[1]
repository = runtime.parents[1]
examples = args.examples or repository / 'examples'
if args.compiler and not examples.is_dir():
    parser.error('--compiler requires --examples pointing to the Nexa examples directory')
editors = [(name, shutil.which(name)) for name in ('nvim', 'vim')]
if not any(binary for _, binary in editors):
    raise SystemExit('Install Neovim or Vim to run the syntax checks')

with tempfile.TemporaryDirectory(prefix='nexa-editor-') as directory:
    result = Path(directory) / 'errors.txt'
    env = dict(os.environ, NEXA_EDITOR_RUNTIME=str(runtime), NEXA_EDITOR_RESULTS=str(result))
    for name, binary in editors:
        if binary is None:
            print(f'SKIP {name}: executable unavailable')
            continue
        scripts = ['syntax.vim', 'colors.lua'] if name == 'nvim' else ['syntax.vim']
        for script in scripts:
            result.unlink(missing_ok=True)
            command = [binary, '-u', 'NONE', '-i', 'NONE', '-n']
            command += ['--headless'] if name == 'nvim' else ['-es']
            command += ['-S', str(runtime / 'tests' / script)]
            completed = subprocess.run(command, env=env, capture_output=True, text=True, timeout=30)
            errors = result.read_text() if result.exists() else 'Test did not finish\n'
            if completed.returncode or errors:
                raise SystemExit(f'FAIL {name} {script}\n{errors}{completed.stdout}{completed.stderr}')
            print(f'PASS {name} {script}')

        # Real startup: the runtime loader, not the test, must source the plugin.
        init = Path(directory) / 'init.vim'
        init.write_text('set nocompatible\n'
                        'execute "set runtimepath^=" . fnameescape($NEXA_EDITOR_RUNTIME)\n'
                        'filetype plugin on\nsyntax enable\n')
        result.unlink(missing_ok=True)
        command = [binary, '-u', str(init), '-i', 'NONE', '-n']
        command += ['--headless'] if name == 'nvim' else ['-es']
        command += [str(runtime / 'tests/spectrum.nexa')]
        for check in ["call assert_equal('nexa', &filetype)",
                      "call assert_equal('nexa', b:current_syntax)",
                      "call assert_equal(1, get(g:, 'loaded_nexa', 0))",
                      "call assert_equal('', v:errmsg)",
                      "call writefile(v:errors, $NEXA_EDITOR_RESULTS)",
                      'if !empty(v:errors) | cquit | endif', 'qa!']:
            command += ['-c', check]
        completed = subprocess.run(command, env=env, capture_output=True, text=True, timeout=30)
        errors = result.read_text() if result.exists() else 'Startup test did not finish\n'
        if completed.returncode or errors:
            raise SystemExit(f'FAIL {name} startup\n{errors}{completed.stdout}{completed.stderr}')
        print(f'PASS {name} automatic startup loading')

if args.compiler:
    compiler = args.compiler.resolve()
    sources = [runtime / 'tests/spectrum.nexa', *sorted(examples.rglob('*.nexa'))]
    for source in sources:
        subprocess.run([str(compiler), 'check', str(source)], check=True, timeout=30)
    print(f'PASS compiler checked {len(sources)} Nexa fixtures/examples')

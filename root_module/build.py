#!/usr/bin/env python3
"""Build the Android audio effect and include its complete source in the ZIP.

Run python build.py --ndk /path/to/android-ndk from the module source folder.
The default destination is build/SkiftSoundLab-RootDSP-v1.0.zip.
"""
import argparse
import os
from pathlib import Path
import platform
import subprocess
import tempfile
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parent
TOP = ROOT if (ROOT / 'LICENSE').exists() else ROOT.parent
TARGETS = {'lib': 'armv7a-linux-androideabi24', 'lib64': 'aarch64-linux-android24'}


def write(archive, name, data):
    info = ZipInfo(name)
    info.create_system = 3
    info.external_attr = (0o100755 if name.endswith(('update-binary', '.sh')) else 0o100644) << 16
    archive.writestr(info, data, compress_type=ZIP_DEFLATED)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ndk', type=Path, default=os.environ.get('ANDROID_NDK_HOME'))
    parser.add_argument('--output', type=Path, default=ROOT / 'build/SkiftSoundLab-RootDSP-v1.0.zip')
    args = parser.parse_args()
    if not args.ndk:
        parser.error('Set ANDROID_NDK_HOME or pass --ndk (tested with 28.2.13676358)')
    host = platform.system().lower()
    compiler = args.ndk / 'toolchains/llvm/prebuilt' / (host + '-x86_64') / 'bin'
    clang = compiler / ('clang++.exe' if host == 'windows' else 'clang++')
    if not clang.is_file():
        parser.error(f'Cannot find {clang}')

    out = args.output.resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        artifact = Path(tmp) / out.name
        with ZipFile(artifact, 'w') as archive:
            for folder, target in TARGETS.items():
                lib = Path(tmp) / 'liblarrbi_fx.so'
                subprocess.run([
                    str(clang.resolve()), '--target=' + target, '-std=c++17',
                    '-O3', '-fPIC', '-fvisibility=hidden', '-shared', '-static-libstdc++',
                    '-Wl,-soname,liblarrbi_fx.so', '-Wl,-z,max-page-size=16384',
                    '-Wl,--no-undefined', '-s', 'jni/larrbi_audio_effect.cpp',
                    '-llog', '-o', str(lib),
                ], check=True, cwd=ROOT)
                write(archive, f'system/vendor/{folder}/soundfx/{lib.name}', lib.read_bytes())

            for path in sorted((ROOT / 'module').rglob('*')):
                if not path.is_file() or path.name.endswith('.so'):
                    continue
                data = path.read_bytes().replace(b'\r\n', b'\n')
                write(archive, path.relative_to(ROOT / 'module').as_posix(), data)
                write(archive, 'source/' + path.relative_to(ROOT).as_posix(), data)
            for path in [ROOT / 'build.py', *sorted((ROOT / 'jni').glob('*'))]:
                if path.is_file():
                    write(archive, 'source/' + path.relative_to(ROOT).as_posix(),
                          path.read_bytes().replace(b'\r\n', b'\n'))
            for name in ['LICENSE', 'NOTICE', 'THIRD_PARTY_NOTICES.md',
                         'assets/licenses/Apache-2.0.txt', 'assets/licenses/LLVM-runtime.txt']:
                write(archive, 'source/' + name, (TOP / name).read_bytes().replace(b'\r\n', b'\n'))
        artifact.replace(out)
    print(out)


if __name__ == '__main__':
    main()

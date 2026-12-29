#!/usr/bin/env python3
"""Speaks the celebration words ("Four!", "Six!", "Out!") with Kokoro TTS.

Kokoro-82M and its voices are Apache-2.0 (commercial use allowed), so the
generated speech is free to ship. Run with a Python that has `kokoro` and
`soundfile` installed (see tool/README_sounds.md):

    python tool/gen_voice.py OUT_DIR [voice ...]

Writes OUT_DIR/<voice>_<word>.wav (24 kHz mono). tool/gen_sounds.py then
mixes the chosen voice over the music stingers.
"""

import os
import sys

import espeakng_loader
import numpy as np
import soundfile as sf
from phonemizer.backend.espeak.wrapper import EspeakWrapper

# The espeak-ng wheel ships a build-machine data path; point it at its own data.
EspeakWrapper.set_library(espeakng_loader.get_library_path())
# espeak-ng rejects data paths longer than ~160 chars: KOKORO_ESPEAK_DATA
# can point at a copy in a shorter folder.
EspeakWrapper.set_data_path(os.environ.get('KOKORO_ESPEAK_DATA') or espeakng_loader.get_data_path())
# phonemizer bug: __init__ reads the instance's (still empty) data path and
# never the class-level one set above. Fall back to the class value.
EspeakWrapper.data_path = property(
    lambda self: self._data_path or EspeakWrapper._ESPEAK_DATA_PATH)

from kokoro import KPipeline  # noqa: E402

# Importing kokoro (misaki) resets the data path: set it again.
EspeakWrapper.set_data_path(os.environ.get('KOKORO_ESPEAK_DATA') or espeakng_loader.get_data_path())

WORDS = {'four': 'Four!', 'six': 'Six!', 'out': 'Out!'}


def main():
    out = sys.argv[1]
    voices = sys.argv[2:] or ['bm_george']
    os.makedirs(out, exist_ok=True)
    pipes = {}
    for v in voices:
        lang = v[0]  # 'a' American, 'b' British
        pipe = pipes.setdefault(lang, KPipeline(lang_code=lang))
        for key, text in WORDS.items():
            audio = [np.asarray(a) for _, _, a in pipe(text, voice=v, speed=1.05)]
            sf.write(os.path.join(out, f'{v}_{key}.wav'), np.concatenate(audio), 24000)
            print('wrote', v, key)


if __name__ == '__main__':
    main()

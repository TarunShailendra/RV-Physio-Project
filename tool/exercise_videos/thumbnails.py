"""Cuts the small picture shown beside each exercise in the day's list.

    pip install pillow imageio-ffmpeg
    python tool/exercise_videos/thumbnails.py

Takes a frame from the middle of the hold in assets/videos/<id>.mp4, crops it
to the figure, and writes assets/thumbs/<id>.webp. Run it after re-rendering a
video.
"""

import re
import subprocess
import tempfile
from pathlib import Path

import imageio_ffmpeg
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
VIDEOS = ROOT / 'lib/features/exercise/videos/exercise_videos.g.dart'
OUT = ROOT / 'assets/thumbs'
SIZE = (216, 162)  # 72 x 54 logical pixels at 3x.

# Left, top and width of the crop on a 336 x 189 frame. The height follows
# from the 4:3 shape.
CROPS = {
    'clamshells': (50, 31, 210),
    'diaphragmatic_breathing': (60, 40, 180),
    'leg_circles': (60, 36, 180),
    'leg_scissors': (72, 36, 180),
    'lunges': (40, 37, 172),
    'pelvic_bridging': (60, 40, 180),
    'pelvic_rotations': (75, 46, 188),
    'pelvic_tilt': (62, 40, 180),
    'pfmt_quick_sitting': (102, 32, 172),
    'pfmt_quick_standing': (34, 9, 206),
    'pfmt_quick_supine': (60, 40, 180),
    'pfmt_slow_sitting': (102, 32, 172),
    'pfmt_slow_standing': (34, 9, 206),
    'pfmt_slow_supine': (60, 40, 180),
    'quadruped_arm_leg_raise': (18, 10, 236),
    'side_leg_raise': (52, 27, 216),
    'single_leg_stretch': (60, 30, 204),
    'squats': (62, 35, 172),
    'straight_leg_raise': (50, 35, 190),
    'wall_squat': (128, 27, 172),
}

ENTRY = re.compile(
    r"asset: 'assets/videos/(\w+)\.mp4'.*?"
    r'holdMs: (\d+),\s*outStartMs: (\d+)',
    re.S,
)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, hold, out in ENTRY.findall(VIDEOS.read_text(encoding='utf-8')):
        with tempfile.TemporaryDirectory() as tmp:
            frame = Path(tmp) / 'frame.png'
            subprocess.run(
                [
                    imageio_ffmpeg.get_ffmpeg_exe(), '-y', '-loglevel', 'error',
                    '-ss', str((int(hold) + int(out)) / 2000),
                    '-i', str(ROOT / f'assets/videos/{name}.mp4'),
                    '-frames:v', '1', str(frame),
                ],
                check=True,
            )
            image = Image.open(frame).convert('RGB')
            left, top, width = (v * image.width / 336 for v in CROPS[name])
            box = (left, top, left + width, top + width * 3 / 4)
            image.resize(SIZE, Image.LANCZOS, box=box).save(
                OUT / f'{name}.webp', quality=86, method=6
            )


if __name__ == '__main__':
    main()

import argparse
from pathlib import Path

import coremltools as ct
import torch
from PIL import Image
from torch import nn
from torch.nn import functional as F
from torchvision.transforms.functional import pil_to_tensor

CLASSES = ["SP", "DP", "unknown"]
SIZE = 40


def samples(folder):
    images = []
    for path in sorted(folder.glob("*.png")):
        with Image.open(path) as image:
            images.append(pil_to_tensor(image.convert("L").resize((SIZE, SIZE))))
    if not images:
        raise ValueError(f"No training crops in {folder}")
    return torch.stack(images).float() / 255


def augment(batch):
    count = len(batch)
    matrix = torch.eye(2, 3).repeat(count, 1, 1)
    matrix += torch.randn_like(matrix) * 0.13
    grid = F.affine_grid(matrix, batch.shape, align_corners=False)
    batch = F.grid_sample(batch, grid, padding_mode="border", align_corners=False)
    contrast = torch.rand(count, 1, 1, 1) + 0.5
    brightness = torch.rand(count, 1, 1, 1) * 0.4 - 0.2
    return ((batch - 0.5) * contrast + 0.5 + brightness + torch.randn_like(batch) * 0.04).clamp(
        0, 1
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("crops", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    torch.manual_seed(42)
    torch.set_num_threads(4)
    groups = [samples(args.crops / label) for label in CLASSES]
    layers = []
    channels = 1
    for width in (8, 16, 32):
        layers.extend(
            [
                nn.Conv2d(channels, width, 3, padding=1),
                nn.BatchNorm2d(width),
                nn.ReLU(),
                nn.MaxPool2d(2),
            ]
        )
        channels = width
    model = nn.Sequential(
        *layers, nn.Flatten(), nn.Dropout(0.3), nn.Linear(32 * 5 * 5, len(CLASSES))
    )
    optimizer = torch.optim.AdamW(model.parameters(), lr=0.002)
    targets = torch.arange(len(groups)).repeat_interleave(16)
    for _ in range(1000):
        batch = torch.cat([group[torch.randint(len(group), (16,))] for group in groups])
        loss = F.cross_entropy(model(augment(batch)), targets)
        optimizer.zero_grad()
        loss.backward()
        optimizer.step()

    classifier = nn.Sequential(model.eval(), nn.Softmax(dim=1)).eval()
    shape = (1, 1, SIZE, SIZE)
    traced = torch.jit.trace(classifier, torch.zeros(shape))
    package = ct.convert(
        traced,
        inputs=[
            ct.ImageType(
                name="badge", shape=shape, scale=1 / 255, color_layout=ct.colorlayout.GRAYSCALE
            )
        ],
        classifier_config=ct.ClassifierConfig(CLASSES),
        minimum_deployment_target=ct.target.iOS17,
    )
    package.save(str(args.output))


if __name__ == "__main__":
    main()

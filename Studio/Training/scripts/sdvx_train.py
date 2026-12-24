"""Train the SOUND VOLTEX models and export them to Core ML."""
import argparse
import json
import shutil

import coremltools as ct
import numpy as np
import torch
from _common import MODELS_DIR, OUTPUT_DIR, best_device, load_schema
from export_coreml import _export
from sdvx_synthesize import DIGITS_DATASET, RESULTS_DATASET
from torch import nn
from torch.nn import functional as F
from ultralytics import YOLO

DIGIT_CLASSES = [*"0123456789", "blank"]


class DigitsNet(nn.Module):
    def __init__(self, widths=(24, 48, 96, 128)):
        super().__init__()
        layers, previous = [], 1
        for index, width in enumerate(widths):
            for source in (previous, width):
                layers += [nn.Conv2d(source, width, 3, padding=1, bias=False), nn.BatchNorm2d(width), nn.ReLU()]
            if index < len(widths) - 1:
                layers.append(nn.MaxPool2d(2))
            previous = width
        self.f = nn.Sequential(*layers)
        self.h = nn.Conv2d(previous, 128, (6, 8), stride=(1, 4))
        self.o = nn.Conv2d(128, len(DIGIT_CLASSES), 1)
        self.d = nn.Dropout(0.2)

    def forward(self, x):
        mean = x.mean((2, 3), keepdim=True)
        deviation = ((x - mean) ** 2).mean((2, 3), keepdim=True).sqrt()
        x = F.relu(self.h(self.f((x - mean) / (deviation + 0.02))))
        return self.o(self.d(x)).squeeze(2).flip(2).transpose(1, 2)


class DigitsClassifier(nn.Module):
    def __init__(self, net):
        super().__init__()
        self.net = net

    def forward(self, x):
        return self.net(x).softmax(2)


def load_crops(part):
    data = np.load(DIGITS_DATASET / f"{part}.npz")
    return torch.tensor(data["crops"]), torch.tensor(data["digits"])


def train_digits(settings, device, weights):
    crops, truth = load_crops("train")
    val_crops, val_truth = load_crops("val")
    net = DigitsNet().to(device)
    batch, epochs = settings["batch"], settings["epochs"]
    optimizer = torch.optim.AdamW(net.parameters(), weight_decay=0.02)
    schedule = torch.optim.lr_scheduler.OneCycleLR(
        optimizer, 3e-3, total_steps=epochs * (len(crops) // batch) + 1
    )
    for epoch in range(epochs):
        net.train()
        order = torch.randperm(len(crops))
        for start in range(0, len(crops) - batch + 1, batch):
            picked = order[start:start + batch]
            output = net(crops[picked].to(device).float()[:, None] / 255)
            loss = F.cross_entropy(output.reshape(-1, len(DIGIT_CLASSES)), truth[picked].to(device).reshape(-1),
                                   ignore_index=-1, label_smoothing=0.03)
            optimizer.zero_grad()
            loss.backward()
            optimizer.step()
            schedule.step()
        net.eval()
        with torch.no_grad():
            output = torch.cat([net(part.to(device).float()[:, None] / 255).cpu() for part in val_crops.split(512)])
        correct = ((output.argmax(2) == val_truth) | (val_truth < 0)).all(1).float().mean().item()
        print(f"epoch {epoch + 1}/{epochs}: {correct:.4f} of validation numbers fully right", flush=True)
        weights.parent.mkdir(parents=True, exist_ok=True)
        torch.save(net.state_dict(), weights)


def export_digits(name, weights):
    net = DigitsNet()
    net.load_state_dict(torch.load(weights, map_location="cpu"))
    shape = (1, 1, 48, 192)
    model = ct.convert(
        torch.jit.trace(DigitsClassifier(net).eval(), torch.rand(shape)),
        inputs=[ct.ImageType(name="image", shape=shape, scale=1 / 255, color_layout=ct.colorlayout.GRAYSCALE)],
        outputs=[ct.TensorType(name="digits", dtype=np.float32)],
        minimum_deployment_target=ct.target.iOS17,
        compute_precision=ct.precision.FLOAT16,
    )
    model.author = "DJDX PEAK training pipeline"
    model.short_description = f"{name}: right-aligned digits of one SOUND VOLTEX result-screen number."
    model.user_defined_metadata["classes_json"] = json.dumps(DIGIT_CLASSES)
    model.user_defined_metadata["schema_version"] = "1"
    destination = OUTPUT_DIR / f"{name}.mlpackage"
    shutil.rmtree(destination, ignore_errors=True)
    model.save(str(destination))
    print(f"  → {destination}")


def train_results(settings, device):
    YOLO(settings["base_weights"]).train(
        data=str(RESULTS_DATASET / "dataset.yaml"), imgsz=settings["image_size"], epochs=settings["epochs"],
        batch=settings["batch"], workers=settings["workers"], device=device, project=str(MODELS_DIR),
        name="sdvx_detector", exist_ok=True, cos_lr=True, plots=False, amp=False, **settings["augmentations"],
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", choices=["results", "digits"], required=True)
    parser.add_argument("--epochs", type=int)
    parser.add_argument("--name", help="override the exported .mlpackage name")
    parser.add_argument("--export-only", action="store_true")
    parser.add_argument("--device", default=best_device())
    args = parser.parse_args()
    schema = load_schema()
    sdvx = schema["sdvx"]
    settings = sdvx["training"][args.target]
    if args.epochs:
        settings["epochs"] = args.epochs
    name = args.name or sdvx["output_names"][args.target]
    OUTPUT_DIR.mkdir(exist_ok=True)

    if args.target == "digits":
        weights = MODELS_DIR / "sdvx_digits" / "best.pt"
        if not args.export_only:
            train_digits(settings, args.device, weights)
        export_digits(name, weights)
        return
    if not args.export_only:
        train_results(settings, args.device)
    _export(MODELS_DIR / "sdvx_detector" / "weights" / "best.pt", name, sdvx["classes"],
            settings["image_size"], schema["coreml"], is_detector=True, game="SOUND VOLTEX")


if __name__ == "__main__":
    main()

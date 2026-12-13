import os
import random
from pathlib import Path
from typing import Optional, Tuple, List, Dict

import numpy as np
from PIL import Image, UnidentifiedImageError
from tqdm import tqdm
import matplotlib.pyplot as plt

import torch
import torch.nn as nn
import torch.nn.functional as F
from torch.cuda.amp import autocast, GradScaler
from torch.utils.data import Dataset, DataLoader, random_split
from torchvision import transforms, models
from scipy.spatial.distance import mahalanobis

class Config:
    ACA_PATH = "/Users/basharrizq/Downloads/lung_colon_image_set/colon_image_sets/colon_aca"
    N_PATH = "/Users/basharrizq/Downloads/lung_colon_image_set/colon_image_sets/colon_n"

    IMG_SIZE = 224
    BATCH_SIZE = 16
    EPOCHS = 30
    LR = 1e-4
    WEIGHT_DECAY = 1e-4
    USE_ADAMW = True

    SAVE_DIR = "./checkpoints"
    EARLY_STOPPING_PATIENCE = 7
    NUM_WORKERS = max(0, os.cpu_count() - 1)

    MAHALANOBIS_THRESHOLD = 100.0  
    CONFIDENCE_THRESHOLD = 0.7

    SEED = 42
    DEVICE = "cuda" if torch.cuda.is_available() else "cpu"
    USE_PRETRAINED = False  

Path(Config.SAVE_DIR).mkdir(parents=True, exist_ok=True)

def seed_everything(seed: int = 42):
    random.seed(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)
    if torch.cuda.is_available():
        torch.cuda.manual_seed_all(seed)

seed_everything(Config.SEED)

class ColonDataset(Dataset):
    def __init__(self, aca_path: str, n_path: str, transform=None):
        self.transform = transform
        self.images: List[str] = []
        self.labels: List[int] = []
        self.class_map = {"colon_aca": 0, "colon_n": 1}

        def add_images_from_folder(folder: str, label: int):
            p = Path(folder)
            if not p.exists():
                print(f"Warning: path {folder} does not exist.")
                return
            for img_path in p.glob("*"):
                if img_path.suffix.lower() not in [".jpg", ".jpeg", ".png", ".bmp", ".tiff"]:
                    continue
                try:
                    with Image.open(img_path) as im:
                        im.verify()
                    self.images.append(str(img_path))
                    self.labels.append(label)
                except (UnidentifiedImageError, OSError, ValueError) as e:
                    print(f"Skipped unreadable image: {img_path} ({e})")

        add_images_from_folder(aca_path, self.class_map["colon_aca"])
        add_images_from_folder(n_path, self.class_map["colon_n"])

        if len(self.images) == 0:
            raise RuntimeError("No valid images found. Check paths in Config.")

        print(f"Loaded {len(self.images)} images")
        for k, v in self.class_map.items():
            print(f"  {k}: {self.labels.count(v)}")

    def __len__(self):
        return len(self.images)

    def __getitem__(self, idx):
        img_path = self.images[idx]
        label = int(self.labels[idx])
        try:
            img = Image.open(img_path).convert("RGB")
        except Exception as e:
            print(f"Warning: failed to open {img_path}: {e}")
            img = Image.new("RGB", (Config.IMG_SIZE, Config.IMG_SIZE), (0, 0, 0))

        if self.transform:
            img = self.transform(img)

        return img, label

class SimpleColonClassifier(nn.Module):
   
    def __init__(self, num_classes: int = 2, use_pretrained: bool = False):
        super().__init__()

        try:
            if use_pretrained:
                weights = models.DenseNet121_Weights.DEFAULT
                self.backbone = models.densenet121(weights=weights)
            else:
                self.backbone = models.densenet121(weights=None)
        except Exception:
            try:
                self.backbone = models.densenet121(pretrained=use_pretrained)
            except Exception as e:
                print("Warning: failed to create DenseNet - falling back to small ConvNet:", e)
                self.backbone = None

        if self.backbone is not None:
            
            for param in self.backbone.features.parameters():
                param.requires_grad = False

            in_features = self.backbone.classifier.in_features
            self.classifier = nn.Sequential(
                nn.Dropout(0.5),
                nn.Linear(in_features, num_classes)
            )
            self.backbone.classifier = self.classifier
        else:
            self.small_net = nn.Sequential(
                nn.Conv2d(3, 32, 3, stride=2, padding=1),
                nn.ReLU(inplace=True),
                nn.MaxPool2d(2),
                nn.Conv2d(32, 64, 3, padding=1),
                nn.ReLU(inplace=True),
                nn.AdaptiveAvgPool2d((1, 1)),
                nn.Flatten(),
                nn.Linear(64, num_classes)
            )

    def extract_features(self, x: torch.Tensor) -> torch.Tensor:
        if hasattr(self, "backbone") and self.backbone is not None:
            feats = self.backbone.features(x)
            feats = F.relu(feats, inplace=True)
            feats = F.adaptive_avg_pool2d(feats, (1, 1))
            feats = torch.flatten(feats, 1)
            return feats
        else:
            
            out = self.small_net[0:6](x)  
            out = self.small_net[6](out)
            out = out.flatten(1)
            return out

    def forward(self, x: torch.Tensor, return_features: bool = False):
        feats = self.extract_features(x)
        if hasattr(self, "backbone") and self.backbone is not None:
            logits = self.backbone.classifier(feats)
        else:
            logits = self.small_net[-1](feats)

        if return_features:
            return logits, feats
        return logits

def create_transforms() -> Tuple[transforms.Compose, transforms.Compose]:
    train_transform = transforms.Compose([
        transforms.RandomResizedCrop(Config.IMG_SIZE),
        transforms.RandomHorizontalFlip(),
        transforms.RandomRotation(10),
        transforms.ToTensor(),
        transforms.Normalize([0.485, 0.456, 0.406],
                             [0.229, 0.224, 0.225])
    ])
    val_transform = transforms.Compose([
        transforms.Resize((Config.IMG_SIZE, Config.IMG_SIZE)),
        transforms.ToTensor(),
        transforms.Normalize([0.485, 0.456, 0.406],
                             [0.229, 0.224, 0.225])
    ])
    return train_transform, val_transform

def safe_split_dataset(dataset: Dataset, train_ratio=0.8, val_ratio=0.1) -> Tuple[Dataset, Dataset, Dataset]:
    """Split but ensure each split has at least one sample where possible."""
    n = len(dataset)
    if n < 3:
        train_set = dataset
        val_set = dataset
        test_set = dataset
        return train_set, val_set, test_set

    train_size = max(1, int(train_ratio * n))
    val_size = max(1, int(val_ratio * n))
    test_size = n - train_size - val_size
    if test_size < 1:
        test_size = 1
        if train_size + val_size + test_size > n:
            val_size = max(0, n - train_size - test_size)
    lengths = [train_size, val_size, test_size]
    while sum(lengths) != n:
        lengths[1] = max(0, lengths[1] + (n - sum(lengths)))
    return random_split(dataset, lengths)

def train_model() -> Tuple[nn.Module, DataLoader]:
    print("\n" + "=" * 40)
    print("TRAINING DISEASE CLASSIFIER")
    print("=" * 40)

    train_t, val_t = create_transforms()
    dataset = ColonDataset(Config.ACA_PATH, Config.N_PATH, transform=train_t)

    train_set, val_set, test_set = safe_split_dataset(dataset)

    val_set.dataset.transform = val_t
    test_set.dataset.transform = val_t

    train_loader = DataLoader(train_set, batch_size=Config.BATCH_SIZE, shuffle=True,
                              num_workers=Config.NUM_WORKERS, pin_memory=True)
    val_loader = DataLoader(val_set, batch_size=Config.BATCH_SIZE, shuffle=False,
                            num_workers=Config.NUM_WORKERS, pin_memory=True)
    test_loader = DataLoader(test_set, batch_size=Config.BATCH_SIZE, shuffle=False,
                             num_workers=Config.NUM_WORKERS, pin_memory=True)

    device = torch.device(Config.DEVICE)
    print(f"Using device: {device}")

    model = SimpleColonClassifier(num_classes=2, use_pretrained=Config.USE_PRETRAINED)
    model = model.to(device)

    params = [p for p in model.parameters() if p.requires_grad]
    if Config.USE_ADAMW:
        optimizer = torch.optim.AdamW(params, lr=Config.LR, weight_decay=Config.WEIGHT_DECAY)
    else:
        optimizer = torch.optim.Adam(params, lr=Config.LR, weight_decay=Config.WEIGHT_DECAY)

    criterion = nn.CrossEntropyLoss()
    scheduler = torch.optim.lr_scheduler.ReduceLROnPlateau(optimizer,mode="max",factor=0.5,patience=3)

    scaler = GradScaler() if device.type == "cuda" else None

    best_val_acc = 0.0
    best_epoch = 0
    patience = Config.EARLY_STOPPING_PATIENCE

    for epoch in range(1, Config.EPOCHS + 1):
        model.train()
        train_loss = 0.0
        train_correct = 0
        total_train = 0

        pbar = tqdm(train_loader, desc=f"Epoch {epoch}/{Config.EPOCHS} - Train", leave=False)
        for images, labels in pbar:
            images = images.to(device, non_blocking=True)
            labels = labels.to(device, non_blocking=True).long()

            optimizer.zero_grad()
            if scaler is not None:
                with autocast():
                    outputs = model(images)
                    loss = criterion(outputs, labels)
                scaler.scale(loss).backward()
                scaler.step(optimizer)
                scaler.update()
            else:
                outputs = model(images)
                loss = criterion(outputs, labels)
                loss.backward()
                optimizer.step()

            train_loss += loss.item() * images.size(0)
            _, preds = outputs.max(1)
            train_correct += preds.eq(labels).sum().item()
            total_train += images.size(0)
            pbar.set_postfix(loss=loss.item(), acc=100.0 * train_correct / max(1, total_train))

        train_acc = 100.0 * train_correct / max(1, total_train)
        avg_train_loss = train_loss / max(1, total_train)

        model.eval()
        val_correct = 0
        total_val = 0
        val_loss = 0.0

        with torch.no_grad():
            for images, labels in tqdm(val_loader, desc="Validating", leave=False):
                images = images.to(device, non_blocking=True)
                labels = labels.to(device, non_blocking=True).long()
                outputs = model(images)
                loss = criterion(outputs, labels)
                val_loss += loss.item() * images.size(0)
                _, preds = outputs.max(1)
                val_correct += preds.eq(labels).sum().item()
                total_val += images.size(0)

        val_acc = 100.0 * val_correct / max(1, total_val)
        avg_val_loss = val_loss / max(1, total_val)

        scheduler.step(val_acc)

        print(f"Epoch {epoch}/{Config.EPOCHS} | Train Loss: {avg_train_loss:.4f} | Train Acc: {train_acc:.2f}% | Val Loss: {avg_val_loss:.4f} | Val Acc: {val_acc:.2f}%")

        # checkpoint
        if val_acc > best_val_acc:
            best_val_acc = val_acc
            best_epoch = epoch
            torch.save(model.state_dict(), f"{Config.SAVE_DIR}/best_model.pth")
            print(f"  -> Saved best model at epoch {epoch} (Val Acc: {val_acc:.2f}%)")

        # early stopping
        if epoch - best_epoch >= patience:
            print(f"Early stopping: no improvement in {patience} epochs.")
            break

    # load best
    best_path = f"{Config.SAVE_DIR}/best_model.pth"
    if Path(best_path).exists():
        model.load_state_dict(torch.load(best_path, map_location=device))
        print(f"Loaded best model from {best_path}")
    else:
        print("Best model not found, using last model state.")

    model.eval()
    test_correct = 0
    total_test = 0
    with torch.no_grad():
        for images, labels in tqdm(test_loader, desc="Testing", leave=False):
            images = images.to(device, non_blocking=True)
            labels = labels.to(device, non_blocking=True).long()
            outputs = model(images)
            _, preds = outputs.max(1)
            test_correct += preds.eq(labels).sum().item()
            total_test += images.size(0)

    test_acc = 100.0 * test_correct / max(1, total_test)
    print(f"Test Accuracy: {test_acc:.2f}%")

    return model, train_loader

class SimpleOODDetector:
    def __init__(self, model: nn.Module, class_names: Optional[List[str]] = None):
        self.model = model
        self.model.eval()
        self.device = next(model.parameters()).device
        self.class_names = class_names if class_names else ["colon_aca", "colon_n"]
        self.feature_means: List[np.ndarray] = []
        self.cov_matrix: Optional[np.ndarray] = None
        self.threshold: float = Config.MAHALANOBIS_THRESHOLD

    def fit(self, train_loader: DataLoader) -> "SimpleOODDetector":
        print("\n" + "=" * 30)
        print("TRAINING OOD DETECTOR")
        print("=" * 30)

        all_features = []
        all_labels = []

        with torch.no_grad():
            for images, labels in tqdm(train_loader, desc="Extracting features"):
                images = images.to(self.device)
                _, feats = self.model(images, return_features=True)
                all_features.append(feats.cpu().numpy())
                all_labels.append(labels.numpy())

        if len(all_features) == 0:
            raise RuntimeError("No features extracted - check model and data.")

        all_features = np.vstack(all_features)
        all_labels = np.hstack(all_labels)

        n_features = all_features.shape[1]
        self.feature_means = []
        for class_idx in range(len(self.class_names)):
            mask = all_labels == class_idx
            if np.sum(mask) > 0:
                self.feature_means.append(np.mean(all_features[mask], axis=0))
            else:
                self.feature_means.append(np.zeros(n_features))

        self.cov_matrix = np.cov(all_features.T) + 1e-6 * np.eye(n_features)

        distances = []
        try:
            cov_pinv = np.linalg.pinv(self.cov_matrix)
            for feat in all_features:
                min_d = float("inf")
                for m in self.feature_means:
                    d = mahalanobis(feat, m, cov_pinv)
                    if d < min_d:
                        min_d = d
                distances.append(min_d)
            if distances:
                self.threshold = float(np.percentile(distances, 95))
                print(f"Auto-tuned OOD threshold: {self.threshold:.4f}")
        except Exception as e:
            print("Warning: failed to auto-tune threshold:", e)

        print("OOD detector ready.")
        return self

    def predict(self, image_tensor: torch.Tensor) -> Dict:
        
        if image_tensor.dim() == 3:
            image_tensor = image_tensor.unsqueeze(0)
        image_tensor = image_tensor.to(self.device)

        with torch.no_grad():
            logits, feats = self.model(image_tensor, return_features=True)
            probs = F.softmax(logits, dim=1)
            max_prob, pred_idx = probs.max(1)
            max_prob_scalar = max_prob.item()
            pred_idx_scalar = int(pred_idx.item())
            feats_np = feats.cpu().numpy()[0]

            try:
                cov_pinv = np.linalg.pinv(self.cov_matrix)
            except Exception:
                cov_pinv = np.linalg.pinv(self.cov_matrix + 1e-6 * np.eye(self.cov_matrix.shape[0]))

            min_dist = float("inf")
            for m in self.feature_means:
                try:
                    d = mahalanobis(feats_np, m, cov_pinv)
                    if d < min_dist:
                        min_dist = d
                except Exception:
                    pass

            if min_dist > self.threshold:
                confidence = min(1.0, self.threshold / (min_dist + 1e-9))
                return {"prediction": "Unknown", "confidence": confidence, "distance": float(min_dist), "max_prob": max_prob_scalar}
            elif max_prob_scalar < Config.CONFIDENCE_THRESHOLD:
                # Healthy
                return {"prediction": "Healthy", "confidence": float(1.0 - max_prob_scalar), "distance": float(min_dist), "max_prob": max_prob_scalar}
            else:
                return {"prediction": self.class_names[pred_idx_scalar], "confidence": float(max_prob_scalar), "distance": float(min_dist), "max_prob": max_prob_scalar}

# ==================== INFERENCE SYSTEM ====================
class ColonClassifier:
    def __init__(self, model_path: Optional[str] = None):
        self.device = torch.device(Config.DEVICE)
        self.model = SimpleColonClassifier(num_classes=2, use_pretrained=False)
        if model_path and Path(model_path).exists():
            self.model.load_state_dict(torch.load(model_path, map_location=self.device))
            print(f"Loaded model from {model_path}")
        else:
            print("No model path provided or file doesn't exist. Using model weights as-is.")
        self.model.to(self.device)
        self.model.eval()

        self.transform = transforms.Compose([
            transforms.Resize((Config.IMG_SIZE, Config.IMG_SIZE)),
            transforms.ToTensor(),
            transforms.Normalize([0.485, 0.456, 0.406],
                                 [0.229, 0.224, 0.225])
        ])
        self.ood_detector: Optional[SimpleOODDetector] = None

    def train_ood_detector(self, train_loader: DataLoader):
        self.ood_detector = SimpleOODDetector(self.model)
        self.ood_detector.fit(train_loader)

    def classify(self, image_input, visualize: bool = True) -> Dict:
        # convert input
        if isinstance(image_input, str):
            img = Image.open(image_input).convert("RGB")
        elif isinstance(image_input, Image.Image):
            img = image_input
        elif isinstance(image_input, np.ndarray):
            img = Image.fromarray(image_input.astype("uint8"))
        else:
            raise ValueError("Input must be path, PIL Image, or numpy array")

        img_tensor = self.transform(img).unsqueeze(0)
        if self.ood_detector:
            result = self.ood_detector.predict(img_tensor)
        else:
            with torch.no_grad():
                img_tensor = img_tensor.to(self.device)
                logits = self.model(img_tensor)
                probs = F.softmax(logits, dim=1)
                max_prob, pred_idx = probs.max(1)
                result = {"prediction": ["colon_aca", "colon_n"][pred_idx.item()],
                          "confidence": float(max_prob.item()),
                          "distance": 0.0,
                          "max_prob": float(max_prob.item())}

        if visualize:
            self._show_result(img, result)
        return result

    def _show_result(self, img: Image.Image, result: Dict):
        plt.figure(figsize=(8, 4))
        plt.subplot(1, 2, 1)
        plt.imshow(img)
        plt.title("Input Image")
        plt.axis("off")

        plt.subplot(1, 2, 2)
        pred = result.get("prediction", "N/A")
        if pred == "Unknown":
            color = "red"
        elif pred == "Healthy":
            color = "green"
        else:
            color = "orange"

        text = f"Prediction: {pred}\nConfidence: {result.get('confidence', 0.0):.1%}\n"
        if pred != "Unknown":
            text += f"Disease Prob: {result.get('max_prob', 0.0):.1%}\n"
        text += f"OOD Distance: {result.get('distance', 0.0):.4f}"

        plt.text(0.5, 0.5, text, fontsize=12, ha="center", va="center",
                 bbox=dict(boxstyle="round", facecolor=color, alpha=0.25))
        plt.axis("off")
        plt.title("Diagnosis")
        plt.tight_layout()
        plt.show()

    def test_system(self):
        print("\n" + "=" * 30)
        print("TESTING SYSTEM")
        print("=" * 30)

        # 1. Noise
        noise = np.random.randint(0, 255, (Config.IMG_SIZE, Config.IMG_SIZE, 3), dtype=np.uint8)
        res = self.classify(noise, visualize=False)
        print("Random noise ->", res["prediction"])

        # 2. Solid color
        solid = np.full((Config.IMG_SIZE, Config.IMG_SIZE, 3), 128, dtype=np.uint8)
        res = self.classify(solid, visualize=False)
        print("Solid color ->", res["prediction"])

        # 3. Sample from dataset (if available)
        found = []
        for p in [Config.ACA_PATH, Config.N_PATH]:
            pp = Path(p)
            if pp.exists():
                for img in pp.glob("*"):
                    if img.suffix.lower() in [".jpg", ".jpeg", ".png", ".bmp", ".tiff"]:
                        found.append(str(img))
                        break
            if len(found) >= 2:
                break

        for img_path in found:
            try:
                res = self.classify(img_path, visualize=True)
                print(f"{Path(img_path).name} -> {res['prediction']}")
            except Exception as e:
                print("Error testing on", img_path, ":", e)

def main():
    print("COLON CLASSIFICATION SYSTEM")
    print("=" * 50)

    model, train_loader = train_model()
    classifier = ColonClassifier(f"{Config.SAVE_DIR}/best_model.pth")
    classifier.train_ood_detector(train_loader)

    ood_info_path = f"{Config.SAVE_DIR}/ood_detector.npz"
    np.savez(ood_info_path, threshold=classifier.ood_detector.threshold,
             feature_means=np.array(classifier.ood_detector.feature_means, dtype=object),
             cov_matrix=classifier.ood_detector.cov_matrix)
    print("Saved OOD info to", ood_info_path)

    classifier.test_system()
    print("SYSTEM READY. Model & OOD saved in:", Config.SAVE_DIR)

def quick_start():
    print("QUICK TEST (untrained model)")
    classifier = ColonClassifier()
    classifier.test_system()
    print("Note: For real use, run main() to train on your images.")

if __name__ == "__main__":
    print("Data check:")
    aca_exists = Path(Config.ACA_PATH).exists()
    n_exists = Path(Config.N_PATH).exists()
    print(f"  colon_aca: {'Found' if aca_exists else 'Not found'}")
    print(f"  colon_n: {'Found' if n_exists else 'Not found'}")

    if aca_exists and n_exists:
        main()
    else:
        print("Data not found -> running quick_start() (untrained test)")
        quick_start()

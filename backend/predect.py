import torch
import torch.nn as nn
import torch.nn.functional as F
import numpy as np
from PIL import Image
from torchvision import transforms, models
from scipy.spatial.distance import mahalanobis
import os
from pathlib import Path

# ==================== MODEL DEFINITION ====================
class SimpleColonClassifier(nn.Module):
    def __init__(self, num_classes=2):
        super().__init__()
        # Use the same architecture as during training
        self.backbone = models.densenet121(weights=None)
        in_features = self.backbone.classifier.in_features
        
        # Classifier matching training setup
        self.classifier = nn.Sequential(
            nn.Dropout(0.5),
            nn.Linear(in_features, num_classes)
        )
        # Replace the original classifier
        self.backbone.classifier = self.classifier

    def extract_features(self, x):
        feats = self.backbone.features(x)
        feats = F.relu(feats, inplace=True)
        feats = F.adaptive_avg_pool2d(feats, (1, 1))
        feats = torch.flatten(feats, 1)
        return feats

    def forward(self, x, return_features=False):
        feats = self.extract_features(x)
        logits = self.classifier(feats)
        if return_features:
            return logits, feats
        return logits


# ==================== PREDICTOR CLASS ====================
class ColonPredictor:
    def __init__(self, model_path: str = None, ood_path: str = None):
        self.device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
        print(f"Using device: {self.device}")

        # Initialize model
        self.model = SimpleColonClassifier(num_classes=2)
        self.model.to(self.device)
        self.model.eval()

        # Load model weights if provided and exists
        self._load_model(model_path)

        # Image preprocessing
        self.transform = transforms.Compose([
            transforms.Resize((224, 224)),
            transforms.ToTensor(),
            transforms.Normalize(mean=[0.485, 0.456, 0.406],
                               std=[0.229, 0.224, 0.225])
        ])

        # OOD detector state
        self.ood_enabled = False
        self.feature_means = None
        self.cov_pinv = None
        self.ood_threshold = 100.0

        # Load OOD detector if provided
        if ood_path and os.path.exists(ood_path):
            self._load_ood_detector(ood_path)
        elif model_path:
            # Try auto-detecting OOD file in same directory
            model_dir = Path(model_path).parent
            auto_ood = model_dir / "ood_detector.npz"
            if auto_ood.exists():
                print(f"Auto-detected OOD file: {auto_ood}")
                self._load_ood_detector(str(auto_ood))

    def _load_model(self, model_path: str):
        if not model_path or not os.path.exists(model_path):
            print("No valid model path provided → using random weights (predictions unreliable)")
            return

        try:
            state_dict = torch.load(model_path, map_location=self.device)
            # Try to load directly
            self.model.load_state_dict(state_dict, strict=False)
            print(f"✓ Successfully loaded model from: {model_path}")
        except Exception as e:
            print(f"⚠ Error loading model: {e}")
            print("→ Using random weights (predictions will be unreliable)")

    def _load_ood_detector(self, ood_path: str):
        try:
            print(f"Loading OOD detector from: {ood_path}")
            data = np.load(ood_path, allow_pickle=True)
            
            self.feature_means = list(data['feature_means'])
            self.cov_matrix = data['cov_matrix']
            self.ood_threshold = float(data['threshold'])

            # Precompute pseudoinverse for faster Mahalanobis distance
            self.cov_pinv = np.linalg.pinv(self.cov_matrix + 1e-6 * np.eye(self.cov_matrix.shape[0]))
            self.ood_enabled = True
            print(f"✓ OOD detector loaded (threshold: {self.ood_threshold:.2f})")
        except Exception as e:
            print(f"⚠ Failed to load OOD detector: {e}")
            self.ood_enabled = False

    def predict(self, image_path: str):
        if not os.path.exists(image_path):
            return {"error": f"Image not found: {image_path}"}

        try:
            img = Image.open(image_path).convert("RGB")
            img_tensor = self.transform(img).unsqueeze(0).to(self.device)
        except Exception as e:
            return {"error": f"Failed to load/transform image: {str(e)}"}

        with torch.no_grad():
            logits, feats = self.model(img_tensor, return_features=True)
            probs = F.softmax(logits, dim=1)
            max_prob, pred_idx = probs.max(dim=1)
            max_prob = max_prob.item()
            pred_idx = pred_idx.item()

            feats_np = feats.cpu().numpy()[0]

        class_names = ["Adenocarcinoma", "Normal"]

        result = {
            "probability": max_prob,
            "class": class_names[pred_idx],
            "prediction": class_names[pred_idx],
            "is_ood": False,
            "details": ""
        }

        # OOD check
        if self.ood_enabled:
            min_dist = float('inf')
            for mean in self.feature_means:
                try:
                    d = mahalanobis(feats_np, mean, self.cov_pinv)
                    if d < min_dist:
                        min_dist = d
                except:
                    continue

            result["distance"] = min_dist

            if min_dist > self.ood_threshold:
                result.update({
                    "prediction": "Unknown (Out-of-Distribution)",
                    "class": "Unknown",
                    "is_ood": True,
                    "details": f"OOD detected (distance: {min_dist:.2f} > threshold {self.ood_threshold:.2f})"
                })
                return result

        # Confidence check
        if max_prob < 0.7:
            result.update({
                "prediction": "Uncertain (Low Confidence)",
                "details": f"Low confidence: {max_prob:.1%}"
            })

        return result


# ==================== COMMAND-LINE INTERFACE ====================
def main():
    print("=" * 70)
    print(" COLON CANCER IMAGE CLASSIFIER - PREDICTION TOOL ")
    print("=" * 70)

    # Default paths - adjust these to your actual files
    DEFAULT_MODEL = "./checkpoints/best_model.pth"
    DEFAULT_OOD   = "./checkpoints/ood_detector.npz"

    model_path = input(f"Model path (Enter = {DEFAULT_MODEL}): ").strip() or DEFAULT_MODEL
    ood_path   = input(f"OOD detector path (Enter = {DEFAULT_OOD}): ").strip() or DEFAULT_OOD

    try:
        predictor = ColonPredictor(model_path, ood_path)
    except Exception as e:
        print(f"Error initializing predictor: {e}")
        return

    print("\nEnter image paths (one per line). Type 'quit' or 'q' to exit.\n")

    while True:
        img_path = input("Image path: ").strip()
        if img_path.lower() in ['quit', 'q', 'exit']:
            print("Exiting.")
            break
        if not img_path:
            continue

        result = predictor.predict(img_path)

        print("\n" + "=" * 50)
        if "error" in result:
            print(f"ERROR: {result['error']}")
        else:
            print(f"Prediction: {result['prediction']}")
            print(f"Class:      {result['class']}")
            print(f"Confidence: {result['probability']:.1%}")
            if result.get("is_ood"):
                print(f"→ OUT-OF-DISTRIBUTION detected")
                print(f"  Distance: {result.get('distance', 'N/A'):.2f}")
            if result.get("details"):
                print(f"Details: {result['details']}")
        print("=" * 50 + "\n")


if __name__ == "__main__":
    main()
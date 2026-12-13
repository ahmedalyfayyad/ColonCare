import torch
import numpy as np
from PIL import Image
from torchvision import transforms
from scipy.spatial.distance import mahalanobis
import os
from pathlib import Path

# ==================== MODEL ====================
import torch.nn as nn
import torch.nn.functional as F
from torchvision import models

class SimpleColonClassifier(nn.Module):
    def __init__(self, num_classes=2):
        super().__init__()
        # Use the EXACT structure that matches the saved model
        self.backbone = models.densenet121(weights=None)
        
        # Get number of features
        in_features = self.backbone.classifier.in_features
        
        # Create classifier (this matches the training code)
        self.classifier = nn.Sequential(
            nn.Dropout(0.5),
            nn.Linear(in_features, num_classes)
        )
        
        # IMPORTANT: Replace backbone.classifier with our classifier
        self.backbone.classifier = self.classifier
    
    def extract_features(self, x):
        """Extract features from the model"""
        # Use backbone.features like in training
        feats = self.backbone.features(x)
        feats = F.relu(feats, inplace=True)
        feats = F.adaptive_avg_pool2d(feats, (1, 1))
        feats = torch.flatten(feats, 1)
        return feats
    
    def forward(self, x, return_features=False):
        """Forward pass"""
        feats = self.extract_features(x)
        # Use self.classifier (which is also backbone.classifier)
        logits = self.classifier(feats)
        if return_features:
            return logits, feats
        return logits

# ==================== PREDICTOR ====================
class ColonPredictor:
    def __init__(self, model_path=None, ood_path=None):
        self.device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
        print(f"Using device: {self.device}")
        
        # Create model
        self.model = SimpleColonClassifier(num_classes=2)
        
        if model_path and os.path.exists(model_path):
            print(f"Loading model from: {model_path}")
            try:
                # Load state dict
                state_dict = torch.load(model_path, map_location=self.device)
                
                # Try to load with strict=False first (more forgiving)
                try:
                    self.model.load_state_dict(state_dict, strict=True)
                    print("✓ Model loaded successfully (strict=True)")
                except:
                    # If strict=True fails, try strict=False
                    print("Trying with strict=False...")
                    self.model.load_state_dict(state_dict, strict=False)
                    print("✓ Model loaded (some weights ignored)")
                    
            except Exception as e:
                print(f"✗ Error loading model: {e}")
                print("⚠ Using untrained model (random weights)")
        else:
            if model_path:
                print(f"⚠ Model not found at: {model_path}")
            print("⚠ Using untrained model (random weights)")
        
        self.model.to(self.device)
        self.model.eval()
        
        # Transform for images
        self.transform = transforms.Compose([
            transforms.Resize((224, 224)),
            transforms.ToTensor(),
            transforms.Normalize([0.485, 0.456, 0.406],
                                 [0.229, 0.224, 0.225])
        ])
        
        # Load OOD detector
        self.ood_threshold = 40.5  # Default from your output
        self.ood_enabled = False
        
        if ood_path and os.path.exists(ood_path):
            self.load_ood_detector(ood_path)
        elif model_path and os.path.exists(model_path):
            # Try to find OOD file in same directory
            model_dir = Path(model_path).parent
            ood_file = model_dir / "ood_detector.npz"
            if ood_file.exists():
                self.load_ood_detector(str(ood_file))
    
    def load_ood_detector(self, ood_path):
        """Load OOD detector from file"""
        try:
            print(f"Loading OOD detector from: {ood_path}")
            data = np.load(ood_path, allow_pickle=True)
            self.feature_means = list(data['feature_means'])
            self.cov_matrix = data['cov_matrix']
            self.ood_threshold = float(data['threshold'])
            
            # Pre-compute inverse covariance for faster predictions
            self.cov_pinv = np.linalg.pinv(self.cov_matrix + 1e-6 * np.eye(self.cov_matrix.shape[0]))
            self.ood_enabled = True
            print(f"✓ OOD detector loaded (threshold: {self.ood_threshold:.2f})")
        except Exception as e:
            print(f"⚠ Could not load OOD detector: {e}")
            self.ood_enabled = False
    
    def predict(self, image_path):
        """Predict a single image"""
        # Check if image exists
        if not os.path.exists(image_path):
            return {"error": f"Image not found: {image_path}"}
        
        try:
            # Load and transform image
            img = Image.open(image_path).convert('RGB')
            img_tensor = self.transform(img).unsqueeze(0).to(self.device)
        except Exception as e:
            return {"error": f"Cannot load image: {str(e)}"}
        
        with torch.no_grad():
            # Get model predictions
            logits, feats = self.model(img_tensor, return_features=True)
            probs = F.softmax(logits, dim=1)
            max_prob, pred_idx = probs.max(1)
            
            max_prob = max_prob.item()
            pred_idx = pred_idx.item()
            feats_np = feats.cpu().numpy()[0]
            
            # Class names
            class_names = ["Adenocarcinoma", "Normal"]
            
            # Check if it's Out-of-Distribution (Unknown)
            if self.ood_enabled:
                # Calculate Mahalanobis distance
                min_dist = float('inf')
                for mean in self.feature_means:
                    try:
                        d = mahalanobis(feats_np, mean, self.cov_pinv)
                        min_dist = min(min_dist, d)
                    except:
                        pass
                
                # Debug info
                print(f"\n  Mahalanobis distance: {min_dist:.2f}")
                print(f"  OOD threshold: {self.ood_threshold:.2f}")
                
                # Check if OOD (like apple image)
                if min_dist > self.ood_threshold:
                    return {
                        "prediction": "Unknown",
                        "details": "This image appears to be out-of-distribution",
                        "class": "Unknown",
                        "distance": min_dist,
                        "probability": max_prob,
                        "is_ood": True,
                        "class_probabilities": probs.cpu().numpy()[0].tolist()
                    }
            
            # Normal classification
            confidence_threshold = 0.7
            if max_prob < confidence_threshold:
                return {
                    "prediction": "Uncertain (Low Confidence)",
                    "details": f"Model confidence is low ({max_prob:.1%})",
                    "class": class_names[pred_idx],
                    "probability": max_prob,
                    "is_ood": False,
                    "class_probabilities": probs.cpu().numpy()[0].tolist()
                }
            else:
                return {
                    "prediction": f"{class_names[pred_idx]}",
                    "details": f"Classified as {class_names[pred_idx]}",
                    "class": class_names[pred_idx],
                    "probability": max_prob,
                    "is_ood": False,
                    "class_probabilities": probs.cpu().numpy()[0].tolist()
                }
    
    def test_image(self, image_path):
        """Test an image and print results"""
        print(f"\n{'='*50}")
        print(f"Testing: {image_path}")
        print('='*50)
        
        result = self.predict(image_path)
        
        if 'error' in result:
            print(f"❌ Error: {result['error']}")
            return
        
        # Display results
        print("\nRESULTS:")
        print("-" * 30)
        
        if result['is_ood']:
            print(f"🔍 Prediction: {result['prediction']}")
            print(f"   Reason: {result['details']}")
            print(f"   Distance from training data: {result['distance']:.1f}")
            print(f"   Threshold: {self.ood_threshold:.1f}")
            print(f"   (Distance > Threshold: {result['distance']:.1f} > {self.ood_threshold:.1f})")
        else:
            if result['prediction'] == "Uncertain (Low Confidence)":
                print(f"❓ Prediction: {result['prediction']}")
            elif result['class'] == "Adenocarcinoma":
                print(f"⚠ Prediction: {result['prediction']}")
            else:
                print(f"✅ Prediction: {result['prediction']}")
            
            print(f"   Confidence: {result['probability']:.1%}")
        
        # Show class probabilities
        if 'class_probabilities' in result:
            print(f"\nClass Probabilities:")
            classes = ["Adenocarcinoma", "Normal"]
            probs = result['class_probabilities']
            for i, (cls, prob) in enumerate(zip(classes, probs)):
                print(f"   {cls}: {prob:.1%}")
        
        # Recommendations
        print("\nRECOMMENDATION:")
        if result.get('is_ood', False):
            print("💡 This image does not appear to be colon tissue.")
            print("   The model was trained on colon tissue images only.")
        elif result['class'] == "Adenocarcinoma":
            print("🚨 This appears to be adenocarcinoma (cancerous tissue).")
            print("   Please consult a medical specialist for confirmation.")
        elif result['class'] == "Normal":
            print("✅ This appears to be normal colon tissue.")
        else:
            print("📊 Model is uncertain about this image.")
        
        return result

# ==================== MAIN FUNCTION ====================
def main():
    print("=" * 60)
    print("COLON CANCER IMAGE CLASSIFIER")
    print("=" * 60)
    print("This system detects adenocarcinoma in colon tissue images.")
    print("It can also identify when an image is not colon tissue (e.g., apple).\n")
    
    # Get model paths from user
    print("Please provide the model file paths:")
    print("(Press Enter to use default paths)")
    
    # Get model path
    default_model = "./checkpoints/best_model.pth"
    model_input = input(f"1. Model path [{default_model}]: ").strip()
    model_path = model_input if model_input else default_model
    
    # Get OOD detector path
    default_ood = "./checkpoints/ood_detector.npz"
    ood_input = input(f"2. OOD detector path [{default_ood}]: ").strip()
    ood_path = ood_input if ood_input else default_ood
    
    print("\n" + "=" * 60)
    print("Initializing...")
    
    # Initialize predictor
    try:
        predictor = ColonPredictor(model_path, ood_path)
        print("✓ System ready!")
    except Exception as e:
        print(f"✗ Error initializing: {e}")
        print("Please check the file paths and try again.")
        return
    
    # Main prediction loop
    print("\n" + "=" * 60)
    print("READY FOR PREDICTIONS")
    print("Type 'quit', 'exit', or 'q' to stop")
    print("=" * 60)
    
    while True:
        print("\n" + "-" * 40)
        image_path = input("Enter image path to classify: ").strip()
        
        if image_path.lower() in ['quit', 'exit', 'q']:
            print("\nThank you for using the Colon Cancer Classifier!")
            break
        
        if not image_path:
            print("⚠ Please enter a valid image path")
            continue
        
        # Test the image
        predictor.test_image(image_path)

# ==================== QUICK DEMO FUNCTION ====================
def quick_demo():
    """Run a quick demo with example paths"""
    print("=" * 60)
    print("QUICK DEMO MODE")
    print("=" * 60)
    
    # Initialize with default paths
    model_path = "./checkpoints/best_model.pth"
    ood_path = "./checkpoints/ood_detector.npz"
    
    if not os.path.exists(model_path):
        print(f"Model not found at: {model_path}")
        return
    if not os.path.exists(ood_path):
        print(f"OOD detector not found at: {ood_path}")
        return
    
    predictor = ColonPredictor(model_path, ood_path)
    
    print("\nSystem is ready!")
    print("\nYou can test with:")
    print("1. Colon tissue images (from your dataset)")
    print("2. Non-colon images (e.g., apple.jpg, car.jpg, etc.)")
    
    # Ask for one test image
    image_path = input("\nEnter path to test image: ").strip()
    if image_path and os.path.exists(image_path):
        predictor.test_image(image_path)
    else:
        print("Invalid image path.")

# ==================== ENTRY POINT ====================
if __name__ == "__main__":
    print("Colon Cancer Image Classifier")
    print("Version 1.0\n")
    
    print("Choose mode:")
    print("1. Interactive mode (main)")
    print("2. Quick demo")
    print("3. Exit")
    
    choice = input("\nEnter choice (1-3): ").strip()
    
    if choice == "1":
        main()
    elif choice == "2":
        quick_demo()
    elif choice == "3":
        print("Goodbye!")
    else:
        print("Invalid choice. Running interactive mode...")
        main()
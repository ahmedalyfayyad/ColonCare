from flask import Flask, request, jsonify
from flask_cors import CORS
import base64
from datetime import datetime, timezone
from functools import wraps
from io import BytesIO
import os
from PIL import Image
import torch
import torch.nn as nn
import torch.nn.functional as F
import numpy as np
from torchvision import transforms, models
from scipy.spatial.distance import mahalanobis
from pathlib import Path
from openai import OpenAI


MODEL_PATH = "./checkpoints/best_model.pth"
OOD_PATH = "./checkpoints/ood_detector.npz"
CONFIDENCE_THRESHOLD = 0.70
ALLOWED_EXTENSIONS = {"png", "jpg", "jpeg", "tiff", "bmp"}
UPLOAD_FOLDER = "uploads"

OPENAI_API_KEY = os.environ.get("OPENAI_API_KEY", "").strip()
API_SECRET = os.environ.get("API_SECRET", "").strip()

openai_client = OpenAI(api_key=OPENAI_API_KEY) if OPENAI_API_KEY else None


def _resolve_openai_client():
    """Per-request key from X-OpenAI-Key header (app) overrides server env."""
    key = request.headers.get("X-OpenAI-Key", "").strip()
    if key:
        return OpenAI(api_key=key)
    return openai_client


def _require_api_auth():
    """If API_SECRET is set, require matching X-API-Key or Authorization: Bearer."""
    if not API_SECRET:
        return None
    key = request.headers.get("X-API-Key", "").strip()
    auth = request.headers.get("Authorization", "")
    bearer = ""
    if auth.lower().startswith("bearer "):
        bearer = auth[7:].strip()
    if key == API_SECRET or bearer == API_SECRET:
        return None
    return jsonify({"error": "Unauthorized"}), 401


class SimpleColonClassifier(nn.Module):
    """DenseNet121-based classifier with dropout for colon cancer detection."""

    def __init__(self, num_classes=2):
        super().__init__()
        self.backbone = models.densenet121(weights=None)
        in_features = self.backbone.classifier.in_features
        self.classifier = nn.Sequential(
            nn.Dropout(0.5), nn.Linear(in_features, num_classes)
        )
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


class ColonPredictor:
    def __init__(self, model_path: str = None, ood_path: str = None):
        self.device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
        print(f"[INFO] Using device: {self.device}")

        self.model = SimpleColonClassifier(num_classes=2)
        self.model.to(self.device)
        self.model.eval()
        self._load_model(model_path)

        self.transform = transforms.Compose(
            [
                transforms.Resize((224, 224)),
                transforms.ToTensor(),
                transforms.Normalize(
                    mean=[0.485, 0.456, 0.406], std=[0.229, 0.224, 0.225]
                ),
            ]
        )

        self.ood_enabled = False
        self.feature_means = None
        self.cov_pinv = None
        self.ood_threshold = 100.0

        if ood_path and Path(ood_path).is_file():
            self._load_ood_detector(ood_path)

    def _load_model(self, model_path: str):
        if not model_path or not Path(model_path).is_file():
            print("[WARNING] No valid model path → using random weights")
            return
        try:
            state_dict = torch.load(model_path, map_location=self.device)
            self.model.load_state_dict(state_dict, strict=False)
            print(f"[SUCCESS] Loaded model weights from: {model_path}")
        except Exception as e:
            print(f"[ERROR] Failed to load model: {e}")

    def _load_ood_detector(self, ood_path: str):
        try:
            data = np.load(ood_path, allow_pickle=True)
            self.feature_means = list(data["feature_means"])
            self.cov_matrix = data["cov_matrix"]
            self.ood_threshold = float(data["threshold"])
            self.cov_pinv = np.linalg.pinv(
                self.cov_matrix + 1e-6 * np.eye(self.cov_matrix.shape[0])
            )
            self.ood_enabled = True
            print(f"[SUCCESS] OOD detector loaded (threshold: {self.ood_threshold:.2f})")
        except Exception as e:
            print(f"[WARNING] Failed to load OOD detector: {e}")

    def predict(self, image: Image.Image):
        try:
            img_tensor = self.transform(image).unsqueeze(0).to(self.device)
        except Exception as e:
            return {"error": f"Image preprocessing failed: {str(e)}"}

        with torch.no_grad():
            logits, feats = self.model(img_tensor, return_features=True)
            probs = F.softmax(logits, dim=1)
            max_prob, pred_idx = probs.max(dim=1)
            max_prob = max_prob.item()
            pred_idx = pred_idx.item()
            feats_np = feats.cpu().numpy()[0]

        class_names = ["Adenocarcinoma", "Normal"]
        result = {
            "prediction": class_names[pred_idx],
            "class": class_names[pred_idx],
            "probability": round(float(max_prob), 4),
            "is_ood": False,
            "details": "",
        }

        if self.ood_enabled:
            min_dist = float("inf")
            for mean in self.feature_means:
                try:
                    dist = mahalanobis(feats_np, mean, self.cov_pinv)
                    min_dist = min(min_dist, dist)
                except Exception:
                    continue
            result["distance"] = round(min_dist, 2)
            if min_dist > self.ood_threshold:
                result.update(
                    {
                        "prediction": "Unknown (Out-of-Distribution)",
                        "class": "Unknown",
                        "is_ood": True,
                        "details": f"OOD detected (distance: {min_dist:.2f} > threshold {self.ood_threshold:.2f})",
                    }
                )
                return result

        if max_prob < CONFIDENCE_THRESHOLD and not result["is_ood"]:
            result.update(
                {
                    "prediction": "Uncertain (Low Confidence)",
                    "details": f"Low confidence prediction ({max_prob:.1%})",
                }
            )

        return result


def build_heuristic_diagnosis_report(pred: dict):
    """Structured report from prediction JSON (always available, no LLM)."""
    label = pred.get("prediction") or pred.get("class") or "Unknown"
    prob = float(pred.get("probability") or 0.0)
    is_ood = bool(pred.get("is_ood", False))
    details = (pred.get("details") or "").strip()
    uncertainty_flags = []
    if is_ood:
        uncertainty_flags.append("out_of_distribution")
    if "Uncertain" in (label or "") or "Low Confidence" in (label or ""):
        uncertainty_flags.append("low_confidence")
    if prob > 0 and prob < CONFIDENCE_THRESHOLD and not is_ood:
        uncertainty_flags.append("below_confidence_threshold")

    if is_ood:
        plain = (
            "The model could not confidently match this image to its training distribution. "
            "Do not rely on this for diagnosis; consult a qualified clinician and consider repeating imaging per protocol."
        )
        conf_summary = "Result not clinically interpretable from this model run (distribution mismatch)."
    elif "Uncertain" in label or "Low Confidence" in label:
        plain = (
            "The model assigned an uncertain label with relatively low confidence. "
            "This is not sufficient for a clinical decision; follow up with your care team and appropriate tests."
        )
        conf_summary = f"Low confidence ({prob:.1%} maximum class probability)."
    elif label == "Adenocarcinoma":
        plain = (
            "The model assigned a finding that may warrant follow-up. This is screening-assistance only and can be wrong; "
            "correlation with pathology and clinician review is required."
        )
        conf_summary = f"Model suggests attention to this finding with reported confidence {prob:.1%}."
    elif label == "Normal":
        plain = (
            "The model’s highest-probability class is consistent with no obvious abnormality in this crop, "
            "but this does not rule out disease elsewhere or in other views. Use only as adjunct to clinical care."
        )
        conf_summary = f"Model favors 'Normal' with {prob:.1%} confidence (screening tool only)."
    else:
        plain = "Review prediction details with a clinician; automated output is not a diagnosis."
        conf_summary = f"Reported label: {label}."

    disclaimer = (
        "This output is generated by machine learning for research or triage support only. "
        "It is not a medical diagnosis and does not replace evaluation by a qualified professional."
    )

    return {
        "label": label,
        "confidence_summary": conf_summary,
        "uncertainty_flags": uncertainty_flags,
        "plain_language_summary": plain,
        "disclaimer": disclaimer,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "details_echo": details,
    }


def maybe_enhance_with_llm(base_report: dict, pred: dict, llm_client=None):
    """Append narrative_suggestions via OpenAI when a client is available (header or env)."""
    client = llm_client
    if not client:
        base_report["report_source"] = "heuristic"
        base_report["narrative_suggestions"] = None
        return base_report

    try:
        user_payload = (
            "Given this automated model output (not validated as medical truth), write 2-4 short bullet sentences "
            "for a patient-facing app: emphasize follow-up with a doctor, do not confirm cancer, no treatment advice. "
            "Plain language. JSON keys only in your reply body are not required; return plain text paragraphs.\n\n"
            f"Prediction JSON: {pred}\n"
            f"Structured summary: {base_report.get('plain_language_summary', '')}"
        )
        response = client.chat.completions.create(
            model="gpt-4o-mini",
            messages=[
                {
                    "role": "system",
                    "content": "You are a careful medical information assistant. Never diagnose. Encourage professional care.",
                },
                {"role": "user", "content": user_payload},
            ],
            temperature=0.4,
            max_tokens=400,
        )
        text = response.choices[0].message.content or ""
        text = (
            text.replace("**", "").replace("*", "").replace("#", "").replace("_", "")
        )
        base_report["narrative_suggestions"] = text.strip()
        base_report["report_source"] = "llm"
    except Exception as e:
        base_report["narrative_suggestions"] = None
        base_report["llm_error"] = str(e)
        base_report["report_source"] = "heuristic"

    return base_report


app = Flask(__name__)
CORS(
    app,
    allow_headers=["Content-Type", "Authorization", "X-API-Key", "X-OpenAI-Key"],
)

predictor = ColonPredictor(MODEL_PATH, OOD_PATH)


@app.before_request
def _auth_gate():
    if request.method == "OPTIONS":
        return None
    if request.path == "/health" and request.method == "GET":
        return None
    return _require_api_auth()


@app.route("/health", methods=["GET"])
def health():
    return jsonify(
        {
            "status": "healthy",
            "device": str(predictor.device),
            "model_loaded": Path(MODEL_PATH).is_file(),
            "ood_enabled": predictor.ood_enabled,
            "openai_configured": bool(OPENAI_API_KEY),
            "openai_header_supported": True,
            "api_auth_required": bool(API_SECRET),
        }
    )


@app.route("/predict", methods=["POST"])
def predict_endpoint():
    if not request.is_json:
        return jsonify({"error": "Request must be JSON"}), 400

    data = request.get_json()
    if "image" not in data:
        return jsonify({"error": "Missing 'image' field"}), 400

    base64_string = data["image"]
    if "," in base64_string:
        base64_string = base64_string.split(",", 1)[1]

    try:
        img_bytes = base64.b64decode(base64_string)
        image = Image.open(BytesIO(img_bytes)).convert("RGB")
    except Exception as e:
        return jsonify({"error": f"Invalid base64 image: {str(e)}"}), 400

    try:
        result = predictor.predict(image)
        return jsonify(result)
    except Exception as e:
        return jsonify({"error": f"Prediction failed: {str(e)}"}), 500


@app.route("/diagnosis-report", methods=["POST"])
def diagnosis_report_endpoint():
    if not request.is_json:
        return jsonify({"error": "Request must be JSON"}), 400
    data = request.get_json()
    pred = data.get("prediction")
    if not isinstance(pred, dict):
        return jsonify({"error": "Missing 'prediction' object"}), 400
    if pred.get("error"):
        return jsonify({"error": "Prediction payload contains error; run /predict first"}), 400

    base = build_heuristic_diagnosis_report(pred)
    report = maybe_enhance_with_llm(base, pred, _resolve_openai_client())
    return jsonify({"diagnosis_report": report})


@app.route("/chat", methods=["POST"])
def chat_endpoint():
    llm = _resolve_openai_client()
    if not llm:
        return jsonify(
            {
                "error": "OpenAI not configured. Set OPENAI_API_KEY on the server or add your key in the app (sent as X-OpenAI-Key).",
            }
        ),
        503

    if not request.is_json:
        return jsonify({"error": "Request must be JSON"}), 400

    data = request.get_json()
    if "message" not in data:
        return jsonify({"error": "Missing 'message' field"}), 400

    user_message = data["message"]

    try:
        response = llm.chat.completions.create(
            model="gpt-4o-mini",
            messages=[{"role": "user", "content": user_message}],
            temperature=0.7,
            max_tokens=500,
        )
        reply = response.choices[0].message.content
        reply = reply.replace("**", "").replace("*", "").replace("#", "").replace("_", "")
        return jsonify({"reply": reply})
    except Exception as e:
        return jsonify({"error": f"OpenAI API error: {str(e)}"}), 500


if __name__ == "__main__":
    print("═" * 100)
    print("Colon Cancer Image Classification API + OpenAI Chatbot")
    print("═" * 100)
    print(f"Model:  {'Loaded' if Path(MODEL_PATH).is_file() else 'NOT FOUND'} → {MODEL_PATH}")
    print(f"OOD:    {'Enabled' if predictor.ood_enabled else 'Disabled'} → {OOD_PATH}")
    print(f"OpenAI: {'Configured' if OPENAI_API_KEY else 'NOT SET (chat/report LLM disabled)'}")
    print(f"API auth: {'Required (API_SECRET set)' if API_SECRET else 'Disabled'}")
    print("Running on http://0.0.0.0:5005")
    print("═" * 100)
    app.run(host="0.0.0.0", port=5005, debug=True)

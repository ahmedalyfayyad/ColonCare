import os
import logging
from typing import Dict, Any
from flask import Flask, request, jsonify
from flask_cors import CORS
from dotenv import load_dotenv
import google.generativeai as genai

load_dotenv()

GEMINI_API_KEY = os.getenv("GEMINI_API_KEY")

if not GEMINI_API_KEY:
    raise RuntimeError("GEMINI_API_KEY is not set in environment variables")

genai.configure(api_key=GEMINI_API_KEY)

logging.basicConfig(
    level=logging.INFO,
    format="[%(asctime)s] [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger("GeminiChatbot")

app = Flask(__name__)
CORS(app, resources={r"/*": {"origins": "*"}})

try:
    model = genai.GenerativeModel("gemini-1.5-flash")
except Exception:
    logger.exception("Failed to initialize Gemini model")
    raise


def validate_message_payload(data: Dict[str, Any]) -> str:
    if not data:
        raise ValueError("Request body must be JSON")

    if "message" not in data:
        raise KeyError("Missing 'message' field")

    message = data.get("message")

    if not isinstance(message, str):
        raise TypeError("'message' must be a string")

    message = message.strip()

    if not message:
        raise ValueError("'message' cannot be empty")

    if len(message) > 5000:
        raise ValueError("'message' is too long")

    return message


def format_gemini_response(response) -> str:
    try:
        return response.text.strip()
    except Exception:
        return "I could not generate a valid response at this time."


@app.route("/health", methods=["GET"])
def health_check():
    return jsonify({"status": "ok"}), 200


@app.route("/chat", methods=["POST"])
def chat():
    try:
        data = request.get_json(silent=True)
        user_message = validate_message_payload(data)

        logger.info("Received message: %s", user_message)

        response = model.generate_content(
            user_message,
            generation_config={
                "temperature": 0.7,
                "max_output_tokens": 1024,
            },
            safety_settings={
                "HARM_CATEGORY_HARASSMENT": "BLOCK_NONE",
                "HARM_CATEGORY_HATE_SPEECH": "BLOCK_NONE",
                "HARM_CATEGORY_SEXUALLY_EXPLICIT": "BLOCK_NONE",
                "HARM_CATEGORY_DANGEROUS_CONTENT": "BLOCK_NONE",
            },
        )

        bot_reply = format_gemini_response(response)

        return jsonify({
            "success": True,
            "reply": bot_reply
        }), 200

    except ValueError as e:
        logger.warning("Validation error: %s", e)
        return jsonify({"success": False, "error": str(e)}), 400

    except KeyError as e:
        logger.warning("Missing field: %s", e)
        return jsonify({"success": False, "error": str(e)}), 400

    except TypeError as e:
        logger.warning("Type error: %s", e)
        return jsonify({"success": False, "error": str(e)}), 400

    except genai.types.BlockedPromptException:
        logger.warning("Blocked prompt detected")
        return jsonify({
            "success": False,
            "error": "Message violates content policy"
        }), 403

    except Exception:
        logger.exception("Unhandled server error")
        return jsonify({
            "success": False,
            "error": "Internal server error"
        }), 500


@app.errorhandler(404)
def not_found(_):
    return jsonify({"success": False, "error": "Endpoint not found"}), 404


@app.errorhandler(405)
def method_not_allowed(_):
    return jsonify({"success": False, "error": "Method not allowed"}), 405


@app.errorhandler(500)
def internal_error(_):
    return jsonify({"success": False, "error": "Internal server error"}), 500


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=False)

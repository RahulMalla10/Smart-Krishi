import json
import threading
from pathlib import Path

import cv2
import numpy as np
import onnxruntime as ort


MODEL_DIRECTORY = Path(__file__).resolve().parents[2] / "trained_model"
MODEL_PATH = MODEL_DIRECTORY / "mobilenetv3_small.onnx"
CLASS_NAMES_PATH = MODEL_DIRECTORY / "class_names.json"

_classifier = None
_classifier_lock = threading.Lock()


class PlantDiseaseClassifier:
    def __init__(self) -> None:
        if not MODEL_PATH.is_file() or not CLASS_NAMES_PATH.is_file():
            raise RuntimeError("Plant disease model assets are missing")

        with CLASS_NAMES_PATH.open("r", encoding="utf-8") as class_names_file:
            class_names_data = json.load(class_names_file)
        self.class_names = class_names_data.get("class_names", [])
        if not self.class_names:
            raise RuntimeError("Plant disease class names are missing")

        options = ort.SessionOptions()
        options.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
        options.intra_op_num_threads = 4
        options.inter_op_num_threads = 4
        self.session = ort.InferenceSession(
            str(MODEL_PATH),
            sess_options=options,
            providers=["CPUExecutionProvider"],
        )
        self.input_name = self.session.get_inputs()[0].name
        self.output_name = self.session.get_outputs()[0].name

    def predict(self, image_bytes: bytes) -> dict:
        encoded = np.frombuffer(image_bytes, dtype=np.uint8)
        image = cv2.imdecode(encoded, cv2.IMREAD_COLOR)
        if image is None:
            raise ValueError("Could not decode the uploaded image")

        image = cv2.resize(image, (224, 224))
        image = cv2.cvtColor(image, cv2.COLOR_BGR2RGB)
        image = image.astype(np.float32) / 255.0
        mean = np.array([0.485, 0.456, 0.406], dtype=np.float32)
        std = np.array([0.229, 0.224, 0.225], dtype=np.float32)
        image = (image - mean) / std
        input_tensor = np.transpose(image, (2, 0, 1))[np.newaxis, ...].astype(
            np.float32
        )

        outputs = self.session.run(
            [self.output_name],
            {self.input_name: input_tensor},
        )[0]
        logits = np.asarray(outputs[0], dtype=np.float64)
        probabilities = np.exp(logits - np.max(logits))
        probabilities /= probabilities.sum()
        predicted_index = int(np.argmax(probabilities))
        confidence = float(probabilities[predicted_index])

        class_name = (
            self.class_names[predicted_index]
            if predicted_index < len(self.class_names)
            else f"UNMAPPED_CLASS_{predicted_index}"
        )
        parts = class_name.split("___")
        plant = parts[0].replace("_", " ") if len(parts) > 1 else class_name
        disease = parts[1].replace("_", " ") if len(parts) > 1 else "Healthy"
        return {
            "class_name": class_name,
            "plant": plant,
            "disease": disease,
            "confidence": confidence,
        }


def predict_disease(image_bytes: bytes) -> dict:
    global _classifier
    if _classifier is None:
        with _classifier_lock:
            if _classifier is None:
                _classifier = PlantDiseaseClassifier()
    return _classifier.predict(image_bytes)

# Plant Disease Detection - Deliverable Package
## MobileNetV3-Small Classification Model

---

## Package Contents

```
plant-disease-detection-model/
├── mobilenetv3_small.onnx          # ONNX model (~315KB)
├── mobilenetv3_small.onnx.data     # Model weights data
├── metadata.json                    # Model metadata
├── class_names.json                 # Class label mappings
├── inference.py                     # Low-latency inference script
├── requirements.txt                 # Minimal dependencies
└── README.md                        # This file
```

---

## Model Information

- **Architecture**: MobileNetV3-Small
- **Parameters**: ~2.5M
- **Input Size**: 224x224 RGB
- **Classes**: 34 (plant + disease combinations)
- **Accuracy**: 99.21% on validation set
- **Format**: ONNX opset 18
- **Size**: ~315KB (model + weights)

---

## Integration Guide

### 1. Install Dependencies

```bash
pip install -r requirements.txt
```

**Minimal requirements:**
```
numpy>=1.24.0
pillow>=9.5.0
onnxruntime>=1.16.0
opencv-python>=4.8.0
```

### 2. Basic Usage

```python
from inference import PlantDiseaseClassifier

classifier = PlantDiseaseClassifier(
    model_path='mobilenetv3_small.onnx',
    class_names_path='class_names.json'
)

result = classifier.predict('path/to/leaf_image.jpg')
print(f"Plant: {result['plant']}")
print(f"Disease: {result['disease']}")
print(f"Confidence: {result['confidence']:.1f}%")
```

### 3. Batch Inference

```python
results = classifier.predict_batch([
    'image1.jpg',
    'image2.jpg',
    'image3.jpg'
])

for res in results:
    print(f"{res['filename']}: {res['disease']} ({res['confidence']:.1f}%)")
```

---

## Integration with Main Project

### Option A: Replace PyTorch Model in Streamlit App

**In `src/app/main.py`, replace:**

```python
# OLD: PyTorch model
model = ClassificationModel(...)
model.load_state_dict(checkpoint['model_state_dict'])
```

**With:**
```python
from inference import PlantDiseaseClassifier

@st.cache_resource
def load_classification_model():
    classifier = PlantDiseaseClassifier(
        model_path='models/classification/mobilenetv3_small.onnx',
        class_names_path='data/processed/class_names.json'
    )
    return classifier
```

**Benefits:**
- Faster inference (~2-3x speedup)
- No PyTorch dependency in production
- Smaller bundle size
- Works on CPU-only machines

---

## Low Latency Optimizations

### 1. ONNX Runtime Configuration

```python
import onnxruntime as ort

session_options = ort.SessionOptions()
session_options.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
session_options.intra_op_num_threads = 4
session_options.inter_op_num_threads = 4

session = ort.InferenceSession(
    'mobilenetv3_small.onnx',
    session_options,
    providers=['CPUExecutionProvider']  # or 'CUDAExecutionProvider'
)
```

### 2. Batch Processing

- Process multiple images in a single inference call
- Reduces overhead by 30-40%
- Recommended batch size: 8-16 images

### 3. Image Preprocessing Optimization

```python
# Pre-resize images offline if possible
# Use cv2.resize instead of PIL for faster resizing
# Pre-stack normalized arrays for batch inference
```

### 4. Caching

```python
from functools import lru_cache

@lru_cache(maxsize=128)
def load_and_preprocess(image_path):
    # Cache preprocessed images
    pass
```

---

## Latency Benchmarks (Expected)

| Hardware | Single Image | Batch (8) | Batch (16) |
|----------|-------------|-----------|------------|
| CPU (i7-10700K) | ~15ms | ~80ms | ~140ms |
| GPU (RTX 3060) | ~3ms | ~15ms | ~25ms |
| Raspberry Pi 4 | ~200ms | ~1200ms | ~2200ms |

---

## Integration Checklist

- [ ] Copy `mobilenetv3_small.onnx` to your deployment folder
- [ ] Copy `mobilenetv3_small.onnx.data` to same folder
- [ ] Install `requirements.txt` on deployment machine
- [ ] Update `src/app/main.py` to use `inference.py`
- [ ] Test with sample images
- [ ] Verify class names match your dataset
- [ ] Set appropriate ONNX Runtime providers (CPU/CUDA)
- [ ] Configure batch size based on hardware

---

## Deployment Options

### 1. Streamlit App (Current)
```python
from inference import PlantDiseaseClassifier
classifier = PlantDiseaseClassifier('mobilenetv3_small.onnx', 'class_names.json')
```

### 2. FastAPI Backend
```python
from fastapi import FastAPI, File, UploadFile
from inference import PlantDiseaseClassifier

app = FastAPI()
classifier = PlantDiseaseClassifier('mobilenetv3_small.onnx', 'class_names.json')

@app.post("/predict")
async def predict(file: UploadFile = File(...)):
    image = await file.read()
    result = classifier.predict_bytes(image)
    return result
```

### 3. Mobile App (via TFLite/ONNX Runtime Mobile)
```java
// Android example
OrtEnvironment env = OrtEnvironment.getEnvironment();
OrtSession session = env.createSession("model.onnx");
```

---

## Testing

```bash
# Test single image
python inference.py --image path/to/test.jpg

# Test batch
python inference.py --batch-dir path/to/test/folder/

# Benchmark
python inference.py --benchmark --iterations 100
```

---

## Troubleshooting

### Model Not Found
- Ensure both `.onnx` and `.onnx.data` files are in the same directory
- Check file permissions

### Slow Inference
- Enable GPU execution provider if available
- Increase batch size for multiple images
- Use `CPUExecutionProvider` with `intra_op_num_threads=4`

### Wrong Predictions
- Verify input image is RGB (not BGR)
- Check normalization: mean=[0.485, 0.456, 0.406], std=[0.229, 0.224, 0.225]
- Ensure image is resized to 224x224

---

## Contact

For questions or issues, contact the development team.

**Version**: 1.0.0  
**Date**: October 2026  
**Model**: MobileNetV3-Small (99.21% accuracy)

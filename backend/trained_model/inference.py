import numpy as np
import cv2
import json
import time
from pathlib import Path
from typing import List, Dict, Optional
import onnxruntime as ort


class PlantDiseaseClassifier:
    def __init__(self, model_path: str, class_names_path: str, use_gpu: bool = False):
        self.model_path = model_path
        self.class_names = self._load_class_names(class_names_path)
        self.session = self._create_session(use_gpu)
        self.input_name = self.session.get_inputs()[0].name
        self.output_name = self.session.get_outputs()[0].name
    
    def _load_class_names(self, path: str) -> List[str]:
        with open(path, 'r') as f:
            data = json.load(f)
        if isinstance(data, dict):
            return data.get('class_names', [])
        return data
    
    def _create_session(self, use_gpu: bool):
        session_options = ort.SessionOptions()
        session_options.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_ALL
        session_options.intra_op_num_threads = 4
        session_options.inter_op_num_threads = 4
        
        providers = []
        if use_gpu:
            providers.append('CUDAExecutionProvider')
        providers.append('CPUExecutionProvider')
        
        return ort.InferenceSession(self.model_path, session_options, providers=providers)
    
    def _preprocess(self, image: np.ndarray) -> np.ndarray:
        image = cv2.resize(image, (224, 224))
        image = cv2.cvtColor(image, cv2.COLOR_BGR2RGB)
        image = image.astype(np.float32) / 255.0
        image = (image - np.array([0.485, 0.456, 0.406])) / np.array([0.229, 0.224, 0.225])
        image = np.transpose(image, (2, 0, 1))
        return np.expand_dims(image, axis=0).astype(np.float32)
    
    def predict(self, image_input: str) -> Dict:
        image = cv2.imread(image_input)
        if image is None:
            raise ValueError(f"Could not load image: {image_input}")
        
        input_tensor = self._preprocess(image)
        
        start_time = time.perf_counter()
        outputs = self.session.run([self.output_name], {self.input_name: input_tensor})[0]
        latency = time.perf_counter() - start_time
        
        probabilities = self._softmax(outputs[0])
        predicted_idx = np.argmax(probabilities)
        confidence = probabilities[predicted_idx] * 100
        
        class_name = self.class_names[predicted_idx] if predicted_idx < len(self.class_names) else f"Class {predicted_idx}"
        parts = class_name.split('___')
        plant = parts[0].replace('_', ' ') if len(parts) > 1 else class_name
        disease = parts[1].replace('_', ' ') if len(parts) > 1 else "Healthy"
        
        return {
            'plant': plant,
            'disease': disease,
            'confidence': float(confidence),
            'latency_ms': float(latency * 1000),
            'class_index': int(predicted_idx)
        }
    
    def predict_batch(self, image_paths: List[str]) -> List[Dict]:
        batch_size = len(image_paths)
        batch = np.zeros((batch_size, 3, 224, 224), dtype=np.float32)
        
        for i, path in enumerate(image_paths):
            image = cv2.imread(path)
            if image is None:
                raise ValueError(f"Could not load image: {path}")
            batch[i] = self._preprocess(image)[0]
        
        start_time = time.perf_counter()
        outputs = self.session.run([self.output_name], {self.input_name: batch})[0]
        latency = time.perf_counter() - start_time
        
        results = []
        for i in range(batch_size):
            probabilities = self._softmax(outputs[i])
            predicted_idx = np.argmax(probabilities)
            confidence = probabilities[predicted_idx] * 100
            
            class_name = self.class_names[predicted_idx] if predicted_idx < len(self.class_names) else f"Class {predicted_idx}"
            parts = class_name.split('___')
            plant = parts[0].replace('_', ' ') if len(parts) > 1 else class_name
            disease = parts[1].replace('_', ' ') if len(parts) > 1 else "Healthy"
            
            results.append({
                'filename': Path(image_paths[i]).name,
                'plant': plant,
                'disease': disease,
                'confidence': float(confidence),
                'class_index': int(predicted_idx)
            })
        
        results.append({'batch_latency_ms': float(latency * 1000)})
        return results
    
    def predict_bytes(self, image_bytes: bytes) -> Dict:
        nparr = np.frombuffer(image_bytes, np.uint8)
        image = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
        if image is None:
            raise ValueError("Could not decode image bytes")
        
        input_tensor = self._preprocess(image)
        outputs = self.session.run([self.output_name], {self.input_name: input_tensor})[0]
        
        probabilities = self._softmax(outputs[0])
        predicted_idx = np.argmax(probabilities)
        confidence = probabilities[predicted_idx] * 100
        
        class_name = self.class_names[predicted_idx] if predicted_idx < len(self.class_names) else f"Class {predicted_idx}"
        parts = class_name.split('___')
        plant = parts[0].replace('_', ' ') if len(parts) > 1 else class_name
        disease = parts[1].replace('_', ' ') if len(parts) > 1 else "Healthy"
        
        return {
            'plant': plant,
            'disease': disease,
            'confidence': float(confidence),
            'class_index': int(predicted_idx)
        }
    
    @staticmethod
    def _softmax(x: np.ndarray) -> np.ndarray:
        e = np.exp(x - np.max(x))
        return e / e.sum()
    
    def benchmark(self, iterations: int = 100) -> Dict:
        dummy_input = np.random.randn(1, 3, 224, 224).astype(np.float32)
        
        warmup = 10
        for _ in range(warmup):
            self.session.run([self.output_name], {self.input_name: dummy_input})
        
        times = []
        for _ in range(iterations):
            start = time.perf_counter()
            self.session.run([self.output_name], {self.input_name: dummy_input})
            times.append(time.perf_counter() - start)
        
        return {
            'mean_ms': float(np.mean(times) * 1000),
            'std_ms': float(np.std(times) * 1000),
            'min_ms': float(np.min(times) * 1000),
            'max_ms': float(np.max(times) * 1000),
            'iterations': iterations
        }


def main():
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument('--image', type=str, help='Path to image')
    parser.add_argument('--batch-dir', type=str, help='Directory of images')
    parser.add_argument('--benchmark', action='store_true')
    parser.add_argument('--iterations', type=int, default=100)
    parser.add_argument('--gpu', action='store_true')
    args = parser.parse_args()
    
    classifier = PlantDiseaseClassifier(
        model_path='mobilenetv3_small.onnx',
        class_names_path='class_names.json',
        use_gpu=args.gpu
    )
    
    if args.benchmark:
        result = classifier.benchmark(args.iterations)
        print(f"Benchmark ({args.iterations} iterations):")
        print(f"  Mean: {result['mean_ms']:.2f}ms")
        print(f"  Std: {result['std_ms']:.2f}ms")
        print(f"  Min: {result['min_ms']:.2f}ms")
        print(f"  Max: {result['max_ms']:.2f}ms")
    
    elif args.batch_dir:
        image_paths = list(Path(args.batch_dir).glob('*.jpg')) + list(Path(args.batch_dir).glob('*.png'))
        results = classifier.predict_batch([str(p) for p in image_paths])
        for res in results[:-1]:
            print(f"{res['filename']}: {res['disease']} ({res['confidence']:.1f}%)")
        print(f"Batch latency: {results[-1]['batch_latency_ms']:.2f}ms")
    
    elif args.image:
        result = classifier.predict(args.image)
        print(f"Plant: {result['plant']}")
        print(f"Disease: {result['disease']}")
        print(f"Confidence: {result['confidence']:.1f}%")
        print(f"Latency: {result['latency_ms']:.2f}ms")
    
    else:
        parser.print_help()


if __name__ == '__main__':
    main()

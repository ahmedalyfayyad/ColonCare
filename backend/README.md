# Colon Cancer Classification Project

This project implements a deep learning pipeline for **colon histopathology image classification**, distinguishing between **colon adenocarcinoma (colon_aca)** and **healthy tissue (colon_n)**. It also includes a simple **prediction script** for inference and visualization.

---

## 📂 Project Structure

```
colon_back/
├── train.py            # Training script
├── prediction.py       # Inference / prediction script
├── checkpoints/        # Folder for saved model weights
├── test_images/        # Sample images for testing
└── README.md
```

---

## ⚙️ Requirements

* Python >= 3.8
* PyTorch >= 2.x
* torchvision
* numpy
* PIL (Pillow)
* matplotlib
* tqdm
* scipy

Install dependencies with pip:

```bash
pip install torch torchvision numpy pillow matplotlib tqdm scipy
```

---

## 🏋️ Training the Model

Training is handled in `train.py`.

1. **Prepare dataset**
   Organize your dataset like this:

```
dataset/
├── colon_aca/       # adenocarcinoma images
└── colon_n/         # healthy images
```

Update the paths in `train.py` (Config section) if necessary.

2. **Run training:**

```bash
python train.py
```

This will:

* Load and preprocess images.
* Train a DenseNet-based classifier.
* Save the best model to `checkpoints/best_model.pth`.

3. **Training Output:**

* Epoch-wise **train/validation loss and accuracy** will be printed.
* Early stopping is implemented.
* Best model is automatically saved.

---

## 🖼 Prediction / Inference

Use `prediction.py` to classify single images:

```bash
python prediction.py
```

You will be prompted to **enter an image path**:

```
Enter image path: test_images/colonca9.jpeg
colonca9.jpeg -> Prediction: colon_aca, Confidence: 95.32%
```

* The script supports **image paths** (local files).
* Outputs **predicted class** and **confidence score**.
* Automatically handles model loading from `checkpoints/best_model.pth`.

---

## 📊 Visualizing Model Performance

You can generate graphs for:

1. **Training/Validation Loss**
2. **Training/Validation Accuracy**

Example snippet to add at the end of `train.py`:

```python
import matplotlib.pyplot as plt

# Assuming train_loss_list, val_loss_list, train_acc_list, val_acc_list are collected during training

epochs = range(1, len(train_loss_list)+1)

plt.figure(figsize=(12,5))
plt.subplot(1,2,1)
plt.plot(epochs, train_loss_list, label="Train Loss")
plt.plot(epochs, val_loss_list, label="Validation Loss")
plt.xlabel("Epoch")
plt.ylabel("Loss")
plt.title("Training & Validation Loss")
plt.legend()

plt.subplot(1,2,2)
plt.plot(epochs, train_acc_list, label="Train Accuracy")
plt.plot(epochs, val_acc_list, label="Validation Accuracy")
plt.xlabel("Epoch")
plt.ylabel("Accuracy (%)")
plt.title("Training & Validation Accuracy")
plt.legend()

plt.tight_layout()
plt.show()
```

This will give you **clear visual feedback** of model performance over epochs.

---

## 🔧 Notes

* Ensure **all dataset paths** are correct in the scripts.
* If using GPU, PyTorch will automatically detect CUDA (`Config.DEVICE`).
* You can adjust **image size, batch size, learning rate** in `train.py`.
* For inference, the model must be trained first; otherwise, it will run with **untrained weights**.


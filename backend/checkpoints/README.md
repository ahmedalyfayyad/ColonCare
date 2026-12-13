# Checkpoints (not stored in Git)

Place trained weights here locally, for example:

- `best_model.pth` — produced by `python train.py` (see repo `backend/README.md`).
- `ood_detector.npz` / `ood_detector_old.npz` — if you use OOD detection, add them here on the server.

These files are **ignored by Git** because they are large. Use CI artifacts, GitHub Releases, or internal storage to distribute them.

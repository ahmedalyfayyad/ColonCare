// features/prediction/data/models/prediction_result_model.dart
import 'package:coloncare/features/predict/domain/entities/diagnosis_report.dart';
import 'package:coloncare/features/predict/domain/entities/prediction_result.dart';

class PredictionResultModel extends PredictionResult {
  const PredictionResultModel({
    required super.prediction,
    required super.probability,
    required super.isOutOfDistribution,
    required super.distance,
    required super.details,
    super.diagnosisReport,
  });

  factory PredictionResultModel.fromJson(Map<String, dynamic> json) {
    return PredictionResultModel(
      prediction: json['prediction'] as String? ?? 'Unknown',
      probability: (json['probability'] as num?)?.toDouble() ?? 0.0,
      isOutOfDistribution: json['is_ood'] as bool? ?? false,
      distance: (json['distance'] as num?)?.toDouble() ?? 0.0,
      details: json['details'] as String? ?? '',
      diagnosisReport: json['diagnosis_report'] is Map<String, dynamic>
          ? DiagnosisReport.fromJson(
              json['diagnosis_report'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  factory PredictionResultModel.fromPredictionAndReport({
    required PredictionResult base,
    DiagnosisReport? diagnosisReport,
  }) {
    return PredictionResultModel(
      prediction: base.prediction,
      probability: base.probability,
      isOutOfDistribution: base.isOutOfDistribution,
      distance: base.distance,
      details: base.details,
      diagnosisReport: diagnosisReport ?? base.diagnosisReport,
    );
  }

  @override
  Map<String, dynamic> toJson() => {
        'prediction': prediction,
        'probability': probability,
        'is_ood': isOutOfDistribution,
        'distance': distance,
        'details': details,
        if (diagnosisReport != null) 'diagnosis_report': diagnosisReport!.toJson(),
      };
}

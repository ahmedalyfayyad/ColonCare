// features/prediction/domain/entities/prediction_result.dart
import 'package:coloncare/features/predict/domain/entities/diagnosis_report.dart';
import 'package:equatable/equatable.dart';

class PredictionResult extends Equatable {
  final String prediction;        // e.g. "Normal", "Polyp", "Cancer", ...
  final double probability;       // 0.0 to 1.0
  final bool isOutOfDistribution; // true if model considers input unreliable
  final double distance;          // distance to nearest known class (if available)
  final String details;           // optional extra info from model
  final DiagnosisReport? diagnosisReport;

  const PredictionResult({
    required this.prediction,
    required this.probability,
    required this.isOutOfDistribution,
    required this.distance,
    required this.details,
    this.diagnosisReport,
  });

  factory PredictionResult.fromJson(Map<String, dynamic> json) {
    return PredictionResult(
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

  /// Payload shape expected by `POST /diagnosis-report`.
  Map<String, dynamic> toPredictionApiPayload() => {
        'prediction': prediction,
        'probability': probability,
        'is_ood': isOutOfDistribution,
        'details': details,
        'distance': distance,
      };

  Map<String, dynamic> toJson() => {
    'prediction': prediction,
    'probability': probability,
    'is_ood': isOutOfDistribution,
    'distance': distance,
    'details': details,
    if (diagnosisReport != null) 'diagnosis_report': diagnosisReport!.toJson(),
  };

  @override
  List<Object?> get props => [
    prediction,
    probability,
    isOutOfDistribution,
    distance,
    details,
    diagnosisReport,
  ];
}
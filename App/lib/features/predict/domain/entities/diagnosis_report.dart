import 'package:equatable/equatable.dart';

/// Server-generated report from `/diagnosis-report` (heuristic and/or LLM).
class DiagnosisReport extends Equatable {
  final String label;
  final String confidenceSummary;
  final List<String> uncertaintyFlags;
  final String plainLanguageSummary;
  final String disclaimer;
  final String? narrativeSuggestions;
  final String reportSource;
  final String generatedAt;

  const DiagnosisReport({
    required this.label,
    required this.confidenceSummary,
    required this.uncertaintyFlags,
    required this.plainLanguageSummary,
    required this.disclaimer,
    required this.narrativeSuggestions,
    required this.reportSource,
    required this.generatedAt,
  });

  factory DiagnosisReport.fromJson(Map<String, dynamic> json) {
    final flags = json['uncertainty_flags'];
    return DiagnosisReport(
      label: json['label'] as String? ?? '',
      confidenceSummary: json['confidence_summary'] as String? ?? '',
      uncertaintyFlags: flags is List
          ? flags.map((e) => e.toString()).toList()
          : const [],
      plainLanguageSummary: json['plain_language_summary'] as String? ?? '',
      disclaimer: json['disclaimer'] as String? ?? '',
      narrativeSuggestions: json['narrative_suggestions'] as String?,
      reportSource: json['report_source'] as String? ?? 'heuristic',
      generatedAt: json['generated_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'confidence_summary': confidenceSummary,
        'uncertainty_flags': uncertaintyFlags,
        'plain_language_summary': plainLanguageSummary,
        'disclaimer': disclaimer,
        'narrative_suggestions': narrativeSuggestions,
        'report_source': reportSource,
        'generated_at': generatedAt,
      };

  @override
  List<Object?> get props => [
        label,
        confidenceSummary,
        uncertaintyFlags,
        plainLanguageSummary,
        disclaimer,
        narrativeSuggestions,
        reportSource,
        generatedAt,
      ];
}

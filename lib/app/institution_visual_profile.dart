import 'dart:convert';
import 'institution_visual_options.dart';
import 'institution_visual_theme.dart';

/// Portable, non-sensitive visual settings. No personal or academic records.
class InstitutionVisualProfile {
  const InstitutionVisualProfile(this.mode, this.options);
  final String mode;
  final InstitutionVisualOptions options;
  Map<String, dynamic> toJson() {
    if (!InstitutionVisualTheme.modes.contains(mode) || !options.valid) {
      throw const FormatException('invalid visual profile');
    }
    return {
      'version': 1,
      'mode': mode,
      'palette': options.palette,
      'spacing': options.spacing,
      'radius': options.radius
    };
  }

  factory InstitutionVisualProfile.parse(Object? data) {
    if (data is! Map ||
        data.length != 5 ||
        !const ['version', 'mode', 'palette', 'spacing', 'radius']
            .every(data.containsKey) ||
        data['version'] != 1 ||
        data['mode'] is! String ||
        data['palette'] is! String ||
        data['spacing'] is! String ||
        (data['radius'] != null && data['radius'] is! num)) {
      throw const FormatException('invalid visual profile');
    }
    final result = InstitutionVisualProfile(
        data['mode'] as String,
        InstitutionVisualOptions(
            palette: data['palette'] as String,
            spacing: data['spacing'] as String,
            radius: (data['radius'] as num?)?.toDouble()));
    result.toJson();
    return result;
  }
  String get fingerprint => jsonEncode(toJson());
}

class InstitutionVisualRevision {
  const InstitutionVisualRevision(this.revision, this.profile, this.digest);
  final int revision;
  final InstitutionVisualProfile? profile;
  final String? digest;
  factory InstitutionVisualRevision.parse(Object? data) {
    if (data is! Map ||
        data['revision'] is! int ||
        (data['revision'] as int) < 0 ||
        (data['revision'] as int) > 9007199254740991) {
      throw const FormatException('invalid revision');
    }
    final rev = data['revision'] as int;
    if (rev == 0) {
      if (data['profile'] != null || data['digest'] != null) {
        throw const FormatException('invalid empty revision');
      }
      return const InstitutionVisualRevision(0, null, null);
    }
    final digest = data['digest'];
    if (digest is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('invalid digest');
    }
    return InstitutionVisualRevision(
        rev, InstitutionVisualProfile.parse(data['profile']), digest);
  }
}

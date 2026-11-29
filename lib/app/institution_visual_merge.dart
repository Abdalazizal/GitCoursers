import 'institution_visual_profile.dart';

/// Explicit per-field merge, never a last-writer-wins operation. The caller
/// must fence both the local profile and the remote revision before applying.
class InstitutionVisualMerge {
  const InstitutionVisualMerge(this.local, this.remote);
  final InstitutionVisualProfile local, remote;
  static const fields = ['mode', 'palette', 'spacing', 'radius'];
  List<String> get differences {
    final a = local.toJson(), b = remote.toJson();
    return fields.where((k) => a[k] != b[k]).toList(growable: false);
  }

  InstitutionVisualProfile resolve(Set<String> fromRemote) {
    if (fromRemote.any((k) => !fields.contains(k))) {
      throw const FormatException('unknown visual field');
    }
    final a = local.toJson(), b = remote.toJson();
    for (final k in fromRemote) {
      a[k] = b[k];
    }
    return InstitutionVisualProfile.parse(a);
  }
}

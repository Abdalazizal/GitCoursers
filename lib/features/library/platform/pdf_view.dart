// The web browser renders a private Blob; Android uses system PdfRenderer.
// The stub remains available for other platforms without changing dependencies.
export 'pdf_view_stub.dart'
    if (dart.library.io) 'pdf_view_android.dart'
    if (dart.library.html) 'pdf_view_web.dart';

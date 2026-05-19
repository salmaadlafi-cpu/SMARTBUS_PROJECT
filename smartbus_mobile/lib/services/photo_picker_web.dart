import 'dart:async';
import 'dart:html' as html;

Future<String?> pickPhotoDataUrl() {
  final completer = Completer<String?>();
  final input = html.FileUploadInputElement()
    ..accept = 'image/*'
    ..click();

  input.onChange.first.then((_) {
    final file = input.files?.isNotEmpty == true ? input.files!.first : null;
    if (file == null) {
      completer.complete(null);
      return;
    }

    final reader = html.FileReader();
    reader.onLoadEnd.first.then((_) {
      completer.complete(reader.result as String?);
    });
    reader.onError.first.then((_) {
      completer.completeError(Exception('Lecture de la photo impossible'));
    });
    reader.readAsDataUrl(file);
  });

  return completer.future;
}

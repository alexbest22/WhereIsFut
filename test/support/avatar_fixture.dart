import 'dart:typed_data';
import 'dart:ui' as ui;

Future<Uint8List> avatarFixture({int color = 0xff00e676}) async {
  final recorder = ui.PictureRecorder(), canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, 512, 512),
    ui.Paint()..color = const ui.Color(0xff004d40),
  );
  canvas.drawCircle(
    const ui.Offset(256, 190),
    95,
    ui.Paint()..color = ui.Color(color),
  );
  canvas.drawOval(
    const ui.Rect.fromLTWH(80, 290, 352, 300),
    ui.Paint()..color = const ui.Color(0xff00e676),
  );
  final picture = recorder.endRecording(),
      image = await picture.toImage(512, 512);
  try {
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
        .asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}

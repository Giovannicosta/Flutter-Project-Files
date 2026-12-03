import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:csc322_starter_app/features/tables/widgets/infinite_corkboard_canvas.dart';

void main() {
  test('the board camera supports negative and distant coordinates', () {
    final camera = InfiniteBoardController();
    camera.setViewport(const Size(800, 600));

    const worldPoint = Offset(-2000000, 3400000);
    camera.setView(
      centerAt: worldPoint,
      newZoom: 1,
      focalPoint: const Offset(400, 300),
    );

    expect(camera.screenToWorld(const Offset(400, 300)), worldPoint);
    expect(camera.worldToScreen(worldPoint), const Offset(400, 300));
    camera.dispose();
  });

  test('the world location under the cursor stays fixed when zooming', () {
    final camera = InfiniteBoardController();
    camera.setViewport(const Size(800, 600));
    const focalPoint = Offset(210, 155);
    final before = camera.screenToWorld(focalPoint);

    camera.setView(
      centerAt: before,
      newZoom: 2.5,
      focalPoint: focalPoint,
    );

    expect(camera.screenToWorld(focalPoint), before);
    camera.dispose();
  });

  test('panning does not clamp world coordinates', () {
    final camera = InfiniteBoardController();
    camera.pan(const Offset(100000, 100000));
    expect(camera.origin.dx, -100000);
    expect(camera.origin.dy, -100000);
    camera.dispose();
  });
}

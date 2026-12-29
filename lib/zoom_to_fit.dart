import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Fills the width with [child] and zooms it (text, buttons, gaps alike) so
/// that it always fits the height, without scrolling.
///
/// At normal size it may take all of the height but [minRest]. Larger sizes,
/// up to [maxZoom], are used only while [wantRest] stays free. The caller
/// gives the free part to something flexible (the exercise picture).
class ZoomToFit extends SingleChildRenderObjectWidget {
  final double height;
  final double minRest;
  final double wantRest;
  final double maxZoom;

  const ZoomToFit({
    super.key,
    required this.height,
    required this.minRest,
    required this.wantRest,
    this.maxZoom = 1.3,
    required super.child,
  });

  @override
  RenderZoomToFit createRenderObject(BuildContext context) =>
      RenderZoomToFit(height, minRest, wantRest, maxZoom);

  @override
  void updateRenderObject(BuildContext context, RenderZoomToFit r) =>
      r.update(height, minRest, wantRest, maxZoom);
}

class RenderZoomToFit extends RenderProxyBox {
  double _height, _minRest, _wantRest, _maxZoom;
  RenderZoomToFit(this._height, this._minRest, this._wantRest, this._maxZoom);

  double zoom = 1;

  void update(double height, double minRest, double wantRest, double maxZoom) {
    if (height == _height &&
        minRest == _minRest &&
        wantRest == _wantRest &&
        maxZoom == _maxZoom) {
      return;
    }
    _height = height;
    _minRest = minRest;
    _wantRest = wantRest;
    _maxZoom = maxZoom;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = child!;
    final width = constraints.maxWidth;
    double heightAt(double z) {
      c.layout(BoxConstraints.tightFor(width: width / z), parentUsesSize: true);
      return c.size.height * z;
    }

    final most = math.max(0.0, _height - _minRest);
    final roomy = math.max(0.0, _height - _wantRest);
    // [lo] fits (or is the floor), [hi] does not
    double lo, hi, limit;
    if (heightAt(1) > most) {
      (lo, hi, limit) = (0.3, 1, most);
    } else if (heightAt(_maxZoom) <= roomy) {
      (lo, hi, limit) = (_maxZoom, _maxZoom, roomy);
    } else {
      (lo, hi, limit) = (1, _maxZoom, roomy);
    }
    while (hi - lo > 0.004) {
      final mid = (lo + hi) / 2;
      heightAt(mid) <= limit ? lo = mid : hi = mid;
    }
    zoom = lo;
    size = constraints.constrain(Size(width, heightAt(zoom)));
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.scaleByDouble(zoom, zoom, 1, 1);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: Matrix4.diagonal3Values(zoom, zoom, 1),
        position: position,
        hitTest: (r, p) => child!.hitTest(r, position: p),
      );

  @override
  void paint(PaintingContext context, Offset offset) {
    layer = context.pushTransform(
      needsCompositing,
      offset,
      Matrix4.diagonal3Values(zoom, zoom, 1),
      (ctx, o) => ctx.paintChild(child!, o),
      oldLayer: layer as TransformLayer?,
    );
  }
}

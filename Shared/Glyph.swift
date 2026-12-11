import SwiftUI

/// The same eight single-colour marks work on cards, controls and tinted widgets.
enum CoveMark: String, CaseIterable { case fish, shell, rock, paw, kelp, starfish, bubble, scarf }
struct CoveGlyph: Shape {
  let mark: CoveMark
  func path(in rect: CGRect) -> Path {
    var p = Path()
    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    switch mark {
    case .fish:
      p.move(to: pt(4, 13))
      p.addQuadCurve(to: pt(21, 12), control: pt(13, -1))
      p.addLine(to: pt(29, 6))
      p.addLine(to: pt(28, 23))
      p.addLine(to: pt(21, 17))
      p.addQuadCurve(to: pt(4, 15), control: pt(12, 28))
      p.closeSubpath()
      p.addEllipse(in: CGRect(x: 10, y: 11, width: 2.8, height: 2.8))
    case .shell:
      p.move(to: pt(13, 28))
      p.addQuadCurve(to: pt(2, 11), control: pt(2, 17))
      p.addQuadCurve(to: pt(8, 7), control: pt(1, 4))
      p.addQuadCurve(to: pt(15, 5), control: pt(9, 0))
      p.addQuadCurve(to: pt(23, 7), control: pt(21, 0))
      p.addQuadCurve(to: pt(30, 11), control: pt(30, 4))
      p.addQuadCurve(to: pt(19, 28), control: pt(31, 18))
      p.closeSubpath()
      p.move(to: pt(15, 24))
      p.addLine(to: pt(8, 10))
      p.addLine(to: pt(12, 13))
      p.closeSubpath()
      p.move(to: pt(18, 24))
      p.addLine(to: pt(22, 11))
      p.addLine(to: pt(24, 10))
      p.closeSubpath()
    case .rock:
      p.move(to: pt(2, 21))
      p.addQuadCurve(to: pt(12, 7), control: pt(2, 16))
      p.addQuadCurve(to: pt(25, 7), control: pt(19, 2))
      p.addQuadCurve(to: pt(29, 22), control: pt(34, 19))
      p.addQuadCurve(to: pt(5, 26), control: pt(18, 31))
      p.closeSubpath()
    case .paw:
      for (x, y, w, h) in [
        (1, 10, 6, 8), (8, 4, 6, 9), (17, 3, 6, 9), (25, 9, 6, 8), (7, 15, 18, 13),
      ] { p.addEllipse(in: CGRect(x: x, y: y, width: w, height: h)) }
    case .kelp:
      p.move(to: pt(11, 31))
      p.addQuadCurve(to: pt(8, 21), control: pt(15, 26))
      p.addQuadCurve(to: pt(4, 11), control: pt(2, 19))
      p.addQuadCurve(to: pt(14, 19), control: pt(13, 13))
      p.addQuadCurve(to: pt(19, 3), control: pt(12, 10))
      p.addQuadCurve(to: pt(19, 17), control: pt(25, 7))
      p.addQuadCurve(to: pt(28, 12), control: pt(22, 12))
      p.addQuadCurve(to: pt(17, 24), control: pt(26, 21))
      p.addLine(to: pt(14, 31))
      p.closeSubpath()
    case .starfish:
      for i in 0..<10 {
        let a = Double(i) * Double.pi / 5 - 1.5
        let r = i % 2 == 0 ? 14.0 : 6.1
        let v = pt(16 + cos(a) * r, 16 + sin(a) * r)
        if i == 0 { p.move(to: v) } else { p.addLine(to: v) }
      }
      p.closeSubpath()
    case .bubble:
      p.addEllipse(in: CGRect(x: 3, y: 6, width: 22, height: 22))
      p.addEllipse(in: CGRect(x: 7, y: 9, width: 8, height: 5))
      p.addEllipse(in: CGRect(x: 24, y: 2, width: 6, height: 6))
    case .scarf:
      p.addRoundedRect(
        in: CGRect(x: 2, y: 7, width: 26, height: 8), cornerSize: .init(width: 4, height: 4))
      p.move(to: pt(17, 13))
      p.addLine(to: pt(24, 12))
      p.addLine(to: pt(30, 27))
      p.addLine(to: pt(22, 30))
      p.closeSubpath()
    }
    let scale = min(rect.width, rect.height) / 32
    return p.applying(
      CGAffineTransform(translationX: rect.midX - 16 * scale, y: rect.midY - 16 * scale).scaledBy(
        x: scale, y: scale))
  }
}
struct Mark: View {
  var kind: CoveMark
  var size: CGFloat = 20
  var body: some View {
    CoveGlyph(mark: kind).fill(style: FillStyle(eoFill: true)).frame(width: size, height: size)
      .accessibilityHidden(true)
  }
}

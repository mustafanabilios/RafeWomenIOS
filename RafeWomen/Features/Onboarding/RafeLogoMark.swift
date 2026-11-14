//
//  RafeLogoMark.swift
//  RafeWomen
//
//  Brand emblem rendered as vector (no asset dependency), used beside the
//  wordmark on the first onboarding screen so the logo is present from the
//  very first frame.
//

import SwiftUI

// MARK: - Brand asset colors (logo artwork, not theme tokens)

private extension Color {
    static let rafeLogoBase  = Color(.sRGB, red: 239.0/255, green: 231.0/255, blue: 220.0/255)
    static let rafeLogoSwoosh = Color(.sRGB, red: 217.0/255, green: 106.0/255, blue: 95.0/255)
    static let rafeLogoPlum  = Color(.sRGB, red: 58.0/255,  green: 36.0/255,  blue: 48.0/255)
    static let rafeLogoLeaf  = Color(.sRGB, red: 169.0/255, green: 180.0/255, blue: 154.0/255)
    static let rafeLogoVein  = Color(.sRGB, red: 247.0/255, green: 242.0/255, blue: 235.0/255)
}

// MARK: - Minimal absolute SVG path parser (M / L / C / Z)

private enum RafeSVGPath {
    static func path(_ svg: String) -> Path {
        var tokens: [String] = []
        var num = ""
        for ch in svg {
            if ch.isLetter {
                if !num.isEmpty { tokens.append(num); num = "" }
                tokens.append(String(ch))
            } else if ch.isNumber || ch == "." || ch == "-" {
                if ch == "-" && !num.isEmpty { tokens.append(num); num = "" }
                num.append(ch)
            } else if !num.isEmpty {
                tokens.append(num); num = ""
            }
        }
        if !num.isEmpty { tokens.append(num) }

        var path = Path()
        var i = 0
        var cmd: Character = "M"
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        func n() -> CGFloat {
            guard i < tokens.count else { return 0 }
            let v = CGFloat(Double(tokens[i]) ?? 0); i += 1; return v
        }
        while i < tokens.count {
            if tokens[i].count == 1, let c = tokens[i].first, c.isLetter {
                cmd = c; i += 1
            }
            switch cmd {
            case "M":
                let p = CGPoint(x: n(), y: n())
                path.move(to: p); current = p; subpathStart = p; cmd = "L"
            case "L":
                let p = CGPoint(x: n(), y: n())
                path.addLine(to: p); current = p
            case "C":
                let c1 = CGPoint(x: n(), y: n())
                let c2 = CGPoint(x: n(), y: n())
                let p  = CGPoint(x: n(), y: n())
                path.addCurve(to: p, control1: c1, control2: c2); current = p
            case "Z", "z":
                path.closeSubpath(); current = subpathStart; cmd = "M"
            default:
                i += 1
            }
        }
        return path
    }
}

// MARK: - The emblem

struct RafeLogoMark: View {
    var size: CGFloat = 44

    private static let base   = RafeSVGPath.path("M206 524 C168 560 140 610 134 664 C128 724 152 780 204 816 C268 860 360 872 452 856 C540 840 620 808 692 776 C660 760 620 752 576 752 C520 752 460 758 404 752 C340 744 280 720 244 676 C216 640 208 592 216 548 C218 536 214 528 206 524 Z")
    private static let swoosh = RafeSVGPath.path("M726 452 C748 408 792 392 828 408 C872 428 896 480 902 548 C908 620 892 700 852 764 C800 848 700 906 580 926 C460 946 330 928 240 862 C228 852 220 844 216 838 C300 884 400 900 500 888 C610 874 700 826 756 752 C800 694 824 624 824 556 C824 520 816 492 796 478 C780 466 756 462 736 466 C728 468 722 462 726 452 Z")
    private static let letter = RafeSVGPath.path("M266 240 C292 204 334 186 376 188 C424 190 460 220 472 264 C478 288 480 314 480 344 L480 620 C480 668 494 706 526 730 C548 746 574 754 604 758 C540 766 460 768 388 762 C348 758 316 750 296 740 C330 728 350 706 358 672 C362 650 364 624 364 592 L364 336 C364 304 358 280 344 266 C330 252 310 246 286 246 C278 246 270 244 266 240 Z")
    private static let arm    = RafeSVGPath.path("M480 446 C520 406 566 378 620 362 C672 346 726 340 784 340 C762 376 722 404 670 420 C616 436 566 454 532 486 C510 506 494 530 486 558 C482 520 480 482 480 446 Z")
    private static let leaf   = RafeSVGPath.path("M584 318 C590 214 656 124 776 94 C846 76 902 68 940 66 C942 132 930 212 880 270 C830 328 760 354 690 354 C650 354 614 340 584 318 Z")
    private static let vein   = RafeSVGPath.path("M598 306 C660 238 744 186 840 170 C752 210 676 258 628 306 C616 316 604 314 598 306 Z")

    var body: some View {
        Canvas { ctx, sz in
            ctx.scaleBy(x: sz.width / 1024, y: sz.height / 1024)
            ctx.fill(Self.base,   with: .color(.rafeLogoBase))
            ctx.fill(Self.swoosh, with: .color(.rafeLogoSwoosh))
            ctx.fill(Self.letter, with: .color(.rafeLogoPlum))
            ctx.fill(Self.arm,    with: .color(.rafeLogoPlum))
            ctx.fill(Self.leaf,   with: .color(.rafeLogoLeaf))
            ctx.fill(Self.vein,   with: .color(.rafeLogoVein))
        }
        .frame(width: size, height: size)
        .shadow(color: Color.rafeLogoPlum.opacity(0.14), radius: 6, y: 3)
        .accessibilityHidden(true)
    }
}

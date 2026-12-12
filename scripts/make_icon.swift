// Рисует иконку приложения во все размеры .iconset (каждый размер отрисовывается
// векторно, без масштабирования картинки — поэтому чётко даже в 16×16).
// Использование: swift scripts/make_icon.swift <папка.iconset> [preview.png]
import AppKit

// MARK: - Геометрия

/// Сквиркл с «непрерывными» углами, как у системных иконок macOS.
func squircle(_ r: CGRect, n: CGFloat = 5) -> CGPath {
    let path = CGMutablePath()
    let a = r.width / 2, b = r.height / 2
    let cx = r.midX, cy = r.midY
    let steps = 720
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = cx + a * copysign(pow(abs(c), 2 / n), c)
        let y = cy + b * copysign(pow(abs(s), 2 / n), s)
        i == 0 ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
    }
    path.closeSubpath()
    return path
}

func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func linear(_ ctx: CGContext, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                       colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

// MARK: - Рисование (в координатах 1024×1024)

func draw(_ ctx: CGContext, pixels: Int) {
    let s = CGFloat(pixels) / 1024
    ctx.scaleBy(x: s, y: s)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Почти во весь холст — минимальный отступ только под тень.
    let body = CGRect(x: 16, y: 16, width: 992, height: 992)
    let shape = squircle(body)

    // Мягкая тень под иконкой.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: rgb(0x000000, 0.35))
    ctx.addPath(shape); ctx.setFillColor(rgb(0x1B1440)); ctx.fillPath()
    ctx.restoreGState()

    // Фон: глубокий фиолетово-синий градиент.
    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    linear(ctx, [rgb(0x6D5BFF), rgb(0x3B2BB8), rgb(0x1A1458)],
           from: CGPoint(x: 512, y: 1008), to: CGPoint(x: 512, y: 16))
    // Свечение сверху.
    let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: [rgb(0xFFFFFF, 0.28), rgb(0xFFFFFF, 0)] as CFArray, locations: nil)!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 1060), startRadius: 0,
                           endCenter: CGPoint(x: 512, y: 1060), endRadius: 640, options: [])

    // Сетка 3×3 «приложений».
    let tiles: [(UInt32, UInt32)] = [
        (0x5AC8FA, 0x007AFF), (0xFF6B9A, 0xE91E63), (0xFFC24B, 0xFF8A00),
        (0x6EE7A8, 0x16B364), (0xC79BFF, 0x8E44EC), (0xFFE36E, 0xF5B400),
        (0x5EEAD4, 0x0EA5A4), (0xFF8A80, 0xF0362B), (0x9DA8FF, 0x4F5BF0),
    ]
    let cell: CGFloat = 214, gap: CGFloat = 60
    let total = cell * 3 + gap * 2
    let origin = CGPoint(x: (1024 - total) / 2, y: (1024 - total) / 2 - 6)
    for row in 0..<3 {
        for col in 0..<3 {
            let (top, bottom) = tiles[(2 - row) * 3 + col]
            let r = CGRect(x: origin.x + CGFloat(col) * (cell + gap),
                           y: origin.y + CGFloat(row) * (cell + gap),
                           width: cell, height: cell)
            let tile = squircle(r)

            // Тень плитки.
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 22, color: rgb(0x0A0630, 0.45))
            ctx.addPath(tile); ctx.setFillColor(rgb(bottom)); ctx.fillPath()
            ctx.restoreGState()

            // Заливка плитки.
            ctx.saveGState()
            ctx.addPath(tile); ctx.clip()
            linear(ctx, [rgb(top), rgb(bottom)],
                   from: CGPoint(x: r.midX, y: r.maxY), to: CGPoint(x: r.midX, y: r.minY))
            // Блик в верхней половине.
            linear(ctx, [rgb(0xFFFFFF, 0.35), rgb(0xFFFFFF, 0)],
                   from: CGPoint(x: r.midX, y: r.maxY), to: CGPoint(x: r.midX, y: r.midY))
            ctx.restoreGState()

            // Тонкая светлая обводка.
            ctx.addPath(tile)
            ctx.setStrokeColor(rgb(0xFFFFFF, 0.25)); ctx.setLineWidth(3); ctx.strokePath()
        }
    }
    ctx.restoreGState()

    // Обводка всей иконки — чтобы край читался на тёмном Dock.
    ctx.addPath(shape)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.14)); ctx.setLineWidth(4); ctx.strokePath()
}

func render(_ pixels: Int, to url: URL) {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(ctx, pixels: pixels)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

// MARK: - main

let setDir = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: setDir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    render(base, to: setDir.appendingPathComponent("icon_\(base)x\(base).png"))
    render(base * 2, to: setDir.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
if CommandLine.arguments.count > 2 {
    render(1024, to: URL(fileURLWithPath: CommandLine.arguments[2]))
}

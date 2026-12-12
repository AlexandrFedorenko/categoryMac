// Рисует иконку приложения: сетка 3×3 цветных квадратиков на тёмной подложке.
// Использование: swift scripts/make_icon.swift <out.png>
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments[1]
let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()

let inset: CGFloat = 100
let bg = NSBezierPath(roundedRect: NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset),
                      xRadius: 185, yRadius: 185)
NSGradient(starting: NSColor(calibratedRed: 0.20, green: 0.22, blue: 0.32, alpha: 1),
           ending: NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.14, alpha: 1))!
    .draw(in: bg, angle: -90)

let colors: [NSColor] = [.systemBlue, .systemPink, .systemOrange,
                         .systemGreen, .systemPurple, .systemYellow,
                         .systemTeal, .systemRed, .systemIndigo]
let cell: CGFloat = 170, gap: CGFloat = 46
let start = (size - (3 * cell + 2 * gap)) / 2
for row in 0..<3 {
    for col in 0..<3 {
        let r = NSRect(x: start + CGFloat(col) * (cell + gap),
                       y: start + CGFloat(row) * (cell + gap),
                       width: cell, height: cell)
        colors[row * 3 + col].setFill()
        NSBezierPath(roundedRect: r, xRadius: 40, yRadius: 40).fill()
    }
}
img.unlockFocus()

let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))

<?php
declare(strict_types=1);

namespace SaicCampus\Services;

/**
 * Print-ready ID card PDF (CR80 portrait, 54 x 86 mm), zero dependencies.
 * Avatar is embedded when it is a JPEG; otherwise initials are drawn.
 */
final class IdCardPdfService
{
    /**
     * @param array{name:string,idNo:string,dept:string,detailLabel:string,detail:string,blood:string,branch:string,type:string,verified:bool,avatarPath:?string} $d
     */
    public static function render(array $d): string
    {
        $w = 153.0; // 54mm
        $h = 242.0; // 86mm
        $c = [];
        $rect = static function (float $x, float $y, float $rw, float $rh, string $rgb) use (&$c, $h): void {
            $c[] = "{$rgb} rg {$x} " . ($h - $y - $rh) . " {$rw} {$rh} re f";
        };
        $text = static function (string $s, float $x, float $y, float $size, string $rgb, bool $bold = false, string $align = 'left') use (&$c, $h): void {
            $s = self::clean($s);
            if ($s === '') {
                return;
            }
            if ($align === 'center') {
                $x -= self::textWidth($s, $size, $bold) / 2;
            }
            $font = $bold ? 'F2' : 'F1';
            $c[] = "BT /{$font} {$size} Tf {$rgb} rg {$x} " . ($h - $y) . " Td (" . self::esc($s) . ") Tj ET";
        };

        $olive = '0.278 0.341 0.137';
        $dark = '0.180 0.227 0.118';
        $marigold = '0.996 0.784 0.408';
        $ink = '0.059 0.090 0.165';
        $muted = '0.392 0.455 0.545';
        $red = '0.725 0.110 0.110';
        $white = '1 1 1';

        $rect(0, 0, $w, $h, $white);
        $rect(0, 0, $w, 62, $olive);
        $rect(0, 62, $w, 3, $marigold);
        $text('Saic Institute of Management', $w / 2, 20, 8.5, $white, true, 'center');
        $text('& Technology', $w / 2, 31, 8.5, $white, true, 'center');
        $text(($d['branch'] ?: 'Mirpur-14') . ' Campus', $w / 2, 44, 7, $marigold, true, 'center');
        $text($d['type'], $w / 2, 55, 7.5, $white, true, 'center');

        // Photo box
        $px = ($w - 52) / 2;
        $py = 72;
        $rect($px - 2, $py - 2, 56, 68, $olive);
        $jpeg = self::jpegInfo($d['avatarPath'] ?? null);
        if ($jpeg === null) {
            $rect($px, $py, 52, 64, '0.937 0.953 0.882');
            $initial = strtoupper(substr(trim($d['name']), 0, 1) ?: 'S');
            $text($initial, $w / 2, $py + 42, 30, $olive, true, 'center');
        }

        $name = $d['name'];
        $nameSize = self::textWidth($name, 11, true) > $w - 16 ? 9 : 11;
        $text($name, $w / 2, 152, $nameSize, $ink, true, 'center');
        $text(substr($d['dept'], 0, 34), $w / 2, 164, 7.5, $olive, true, 'center');

        $rect(12, 172, $w - 24, 44, '0.973 0.980 0.988');
        $rows = [
            ['ID No', $d['idNo'], $ink],
            [$d['detailLabel'], $d['detail'], $ink],
            ['Blood Group', $d['blood'] ?: 'Not set', $red],
        ];
        foreach ($rows as $i => [$k, $v, $rgb]) {
            $y = 186 + $i * 13;
            $text($k, 18, $y, 7, $muted);
            $text(substr((string) $v, 0, 20), 68, $y, 7.5, $rgb, true);
        }

        $rect(0, $h - 18, $w, 18, $dark);
        $text($d['verified'] ? 'Verified Official Digital ID' : 'Digital ID Preview', $w / 2, $h - 7, 6.5, $white, true, 'center');

        $content = implode("\n", $c);
        if ($jpeg !== null) {
            // Draw photo over the box (PDF image XObject, bottom-left origin)
            $imgY = $h - $py - 64;
            $content .= "\nq 52 0 0 64 {$px} {$imgY} cm /Im1 Do Q";
        }

        // Page 2: Back side with dynamic validity year & institute return info
        $b = [];
        $bRect = static function (float $x, float $y, float $rw, float $rh, string $rgb) use (&$b, $h): void {
            $b[] = "{$rgb} rg {$x} " . ($h - $y - $rh) . " {$rw} {$rh} re f";
        };
        $bText = static function (string $s, float $x, float $y, float $size, string $rgb, bool $bold = false, string $align = 'left') use (&$b, $h): void {
            $s = self::clean($s);
            if ($s === '') {
                return;
            }
            if ($align === 'center') {
                $x -= self::textWidth($s, $size, $bold) / 2;
            }
            $font = $bold ? 'F2' : 'F1';
            $b[] = "BT /{$font} {$size} Tf {$rgb} rg {$x} " . ($h - $y) . " Td (" . self::esc($s) . ") Tj ET";
        };

        $validYear = (int) date('Y') + 4;
        if (preg_match('/\b(20\d{2})\b/', (string) ($d['detail'] ?? ''), $m) === 1) {
            $validYear = (int) $m[1] + 4;
        } elseif (preg_match('/\b(\d{2})\s*[-\/]\s*\d{2}\b/', (string) ($d['detail'] ?? ''), $m) === 1) {
            $validYear = 2000 + (int) $m[1] + 4;
        }

        $bRect(0, 0, $w, $h, $white);
        $bRect(0, 16, $w, 22, '0.06 0.06 0.06');
        $bText("This ID Card is valid up to-{$validYear}", $w / 2, 30, 7.5, $white, true, 'center');
        $bText('If found, please return this card to:', $w / 2, 74, 7.2, $ink, true, 'center');
        $bText('Saic Institute of Management', $w / 2, 92, 8.2, $ink, true, 'center');
        $bText('& Technology', $w / 2, 103, 8.2, $ink, true, 'center');
        $bText('M/3, Section-14, Mirpur', $w / 2, 126, 7.2, $muted, false, 'center');
        $bText('Dhaka-1216, Bangladesh', $w / 2, 138, 7.2, $muted, false, 'center');
        $bText('Tel: 02-48040228', $w / 2, 154, 7.0, $muted, false, 'center');
        $bText('Mobile: 01936006817-8', $w / 2, 166, 7.0, $muted, false, 'center');
        $bRect(0, $h - 28, $w, 28, $olive);
        $bText('Web: simt.edu.bd', $w / 2, $h - 11, 9.0, $white, true, 'center');
        $backContent = implode("\n", $b);

        $objects = [];
        $objects[1] = '<< /Type /Catalog /Pages 2 0 R >>';
        $objects[2] = '<< /Type /Pages /Kids [3 0 R 8 0 R] /Count 2 >>';
        $resources = '<< /Font << /F1 5 0 R /F2 6 0 R >>' . ($jpeg !== null ? ' /XObject << /Im1 7 0 R >>' : '') . ' >>';
        $backResources = '<< /Font << /F1 5 0 R /F2 6 0 R >> >>';
        $objects[3] = "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {$w} {$h}] /Resources {$resources} /Contents 4 0 R >>";
        $objects[4] = '<< /Length ' . strlen($content) . " >>\nstream\n{$content}\nendstream";
        $objects[5] = '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>';
        $objects[6] = '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>';
        if ($jpeg !== null) {
            $objects[7] = "<< /Type /XObject /Subtype /Image /Width {$jpeg['w']} /Height {$jpeg['h']} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length " . strlen($jpeg['data']) . " >>\nstream\n" . $jpeg['data'] . "\nendstream";
        }
        $objects[8] = "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {$w} {$h}] /Resources {$backResources} /Contents 9 0 R >>";
        $objects[9] = '<< /Length ' . strlen($backContent) . " >>\nstream\n{$backContent}\nendstream";

        $pdf = "%PDF-1.4\n";
        $offsets = [];
        foreach ($objects as $n => $body) {
            $offsets[$n] = strlen($pdf);
            $pdf .= "{$n} 0 obj\n{$body}\nendobj\n";
        }
        $xref = strlen($pdf);
        $count = max(array_keys($objects)) + 1;
        $pdf .= "xref\n0 {$count}\n0000000000 65535 f \n";
        for ($i = 1; $i < $count; $i++) {
            $pdf .= sprintf("%010d 00000 n \n", $offsets[$i] ?? 0);
        }
        $pdf .= "trailer\n<< /Size {$count} /Root 1 0 R >>\nstartxref\n{$xref}\n%%EOF";
        return $pdf;
    }

    /** @return array{w:int,h:int,data:string}|null */
    private static function jpegInfo(?string $path): ?array
    {
        if (!$path || !is_file($path)) {
            return null;
        }
        $info = @getimagesize($path);
        if ($info === false) {
            return null;
        }
        $type = (int) $info[2];
        if ($type === IMAGETYPE_JPEG) {
            $data = file_get_contents($path);
            if ($data === false || strlen($data) > 5 * 1024 * 1024) {
                return null;
            }
            return ['w' => (int) $info[0], 'h' => (int) $info[1], 'data' => $data];
        }
        // Convert PNG or WebP avatars to JPEG on the fly when GD is available
        $img = null;
        if ($type === IMAGETYPE_PNG && function_exists('imagecreatefrompng')) {
            $img = @imagecreatefrompng($path);
        } elseif ($type === IMAGETYPE_WEBP && function_exists('imagecreatefromwebp')) {
            $img = @imagecreatefromwebp($path);
        }
        if ($img === null || $img === false) {
            return null;
        }
        $w = imagesx($img);
        $h = imagesy($img);
        $canvas = imagecreatetruecolor($w, $h);
        if ($canvas === false) {
            imagedestroy($img);
            return null;
        }
        $white = imagecolorallocate($canvas, 255, 255, 255);
        imagefilledrectangle($canvas, 0, 0, $w, $h, $white);
        imagecopy($canvas, $img, 0, 0, 0, 0, $w, $h);
        imagedestroy($img);
        ob_start();
        imagejpeg($canvas, null, 88);
        $data = (string) ob_get_clean();
        imagedestroy($canvas);
        if ($data === '' || strlen($data) > 5 * 1024 * 1024) {
            return null;
        }
        return ['w' => $w, 'h' => $h, 'data' => $data];
    }

    private static function clean(string $s): string
    {
        // Core PDF fonts are Latin-1; drop anything outside it.
        $s = preg_replace('/[^\x20-\x7E]/', '', $s) ?? '';
        return trim($s);
    }

    private static function esc(string $s): string
    {
        return str_replace(['\\', '(', ')'], ['\\\\', '\\(', '\\)'], $s);
    }

    private static function textWidth(string $s, float $size, bool $bold): float
    {
        return strlen(self::clean($s)) * $size * ($bold ? 0.58 : 0.52);
    }
}

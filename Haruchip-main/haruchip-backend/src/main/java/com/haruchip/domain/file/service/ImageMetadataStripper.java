package com.haruchip.domain.file.service;

import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.util.Set;

/**
 * 이미지의 위치정보·촬영정보 등 메타데이터 블록만 제거한다 (보안 리뷰 M-5).
 * 픽셀 데이터는 그대로 복사하므로 화질 손실이 없다.
 *
 * <ul>
 *   <li>JPEG: APP1(EXIF/XMP — GPS 좌표가 여기 있음), APP13(IPTC), COM(주석) 세그먼트 제거</li>
 *   <li>PNG : eXIf, tEXt, iTXt, zTXt, tIME 청크 제거</li>
 *   <li>WebP: EXIF, "XMP " 청크 제거 + RIFF 크기·VP8X 플래그 보정</li>
 *   <li>GIF : 블록 구조를 끝(트레일러)까지 엄격히 검증하고, 주석 확장·트레일러 뒤 잔여 바이트를 제거</li>
 * </ul>
 * 형식이 깨져 있으면 IllegalArgumentException → 업로드 거부.
 */
public final class ImageMetadataStripper {

    private ImageMetadataStripper() {
    }

    public static byte[] strip(byte[] data, String ext) {
        return switch (ext) {
            case "jpg" -> stripJpeg(data);
            case "png" -> stripPng(data);
            case "webp" -> stripWebp(data);
            case "gif" -> stripGif(data);
            default -> data;
        };
    }

    static byte[] stripJpeg(byte[] d) {
        if (d.length < 4 || (d[0] & 0xFF) != 0xFF || (d[1] & 0xFF) != 0xD8) throw new IllegalArgumentException("not jpeg");
        ByteArrayOutputStream out = new ByteArrayOutputStream(d.length);
        out.write(0xFF);
        out.write(0xD8);
        int i = 2;
        while (i < d.length) {
            if ((d[i] & 0xFF) != 0xFF) throw new IllegalArgumentException("bad jpeg marker");
            int marker = d[i + 1] & 0xFF;
            if (marker == 0xFF) { // 채움 바이트
                i++;
                continue;
            }
            if (marker == 0xDA) { // Start of Scan: 이후는 압축 데이터 → 끝까지 그대로
                out.write(d, i, d.length - i);
                return out.toByteArray();
            }
            if (marker == 0xD8 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
                out.write(d, i, 2);
                i += 2;
                continue;
            }
            if (marker == 0xD9) {
                out.write(d, i, 2);
                return out.toByteArray();
            }
            if (i + 3 >= d.length) throw new IllegalArgumentException("truncated jpeg");
            int len = ((d[i + 2] & 0xFF) << 8) | (d[i + 3] & 0xFF);
            if (len < 2 || i + 2 + len > d.length) throw new IllegalArgumentException("bad jpeg segment");
            boolean drop = marker == 0xE1 || marker == 0xED || marker == 0xFE;
            if (!drop) out.write(d, i, 2 + len);
            i += 2 + len;
        }
        return out.toByteArray();
    }

    /**
     * GIF 헤더(GIF87a/GIF89a)만 흉내 낸 임의 파일을 막는다. 화면 기술자 → 블록(이미지/확장) → 트레일러(0x3B)까지
     * 구조가 정확히 이어져야 통과하고, 주석 확장(0x21 0xFE)과 트레일러 뒤 바이트는 버린다.
     */
    static byte[] stripGif(byte[] d) {
        if (d.length < 14 || d[0] != 'G' || d[1] != 'I' || d[2] != 'F' || d[3] != '8'
                || (d[4] != '7' && d[4] != '9') || d[5] != 'a') throw new IllegalArgumentException("not gif");
        ByteArrayOutputStream out = new ByteArrayOutputStream(d.length);
        int flags = d[10] & 0xFF;
        int i = 13;
        if ((flags & 0x80) != 0) i += 3 * (1 << ((flags & 0x07) + 1));   // 전역 색상표
        if (i > d.length) throw new IllegalArgumentException("truncated gif");
        out.write(d, 0, i);
        boolean sawImage = false;
        while (i < d.length) {
            int block = d[i] & 0xFF;
            if (block == 0x3B) {                       // 트레일러
                if (!sawImage) throw new IllegalArgumentException("gif without image");
                out.write(0x3B);
                return out.toByteArray();
            }
            if (block == 0x21) {                       // 확장 블록
                if (i + 2 > d.length) throw new IllegalArgumentException("truncated gif");
                int label = d[i + 1] & 0xFF;
                int end = skipSubBlocks(d, i + 2);
                if (label != 0xFE) out.write(d, i, end - i);   // 주석(0xFE)만 제거
                i = end;
            } else if (block == 0x2C) {                // 이미지 블록
                if (i + 10 > d.length) throw new IllegalArgumentException("truncated gif");
                int local = d[i + 9] & 0xFF;
                int p = i + 10;
                if ((local & 0x80) != 0) p += 3 * (1 << ((local & 0x07) + 1));   // 지역 색상표
                if (p >= d.length) throw new IllegalArgumentException("truncated gif");
                int lzw = d[p] & 0xFF;                 // LZW 최소 코드 크기 (2~8)
                if (lzw < 2 || lzw > 8) throw new IllegalArgumentException("bad gif lzw");
                int end = skipSubBlocks(d, p + 1);
                out.write(d, i, end - i);
                sawImage = true;
                i = end;
            } else {
                throw new IllegalArgumentException("bad gif block");
            }
        }
        throw new IllegalArgumentException("gif has no trailer");
    }

    /** 길이-데이터 서브블록들을 길이 0 터미네이터까지 건너뛰고 다음 위치를 돌려준다 */
    private static int skipSubBlocks(byte[] d, int pos) {
        int p = pos;
        while (true) {
            if (p >= d.length) throw new IllegalArgumentException("truncated gif");
            int len = d[p] & 0xFF;
            p += 1 + len;
            if (len == 0) return p;
            if (p > d.length) throw new IllegalArgumentException("truncated gif");
        }
    }

    private static final Set<String> PNG_DROP = Set.of("eXIf", "tEXt", "iTXt", "zTXt", "tIME");

    static byte[] stripPng(byte[] d) {
        if (d.length < 8) throw new IllegalArgumentException("not png");
        ByteArrayOutputStream out = new ByteArrayOutputStream(d.length);
        out.write(d, 0, 8);
        int i = 8;
        while (i + 8 <= d.length) {
            int len = ByteBuffer.wrap(d, i, 4).getInt();
            if (len < 0 || i + 12L + len > d.length) throw new IllegalArgumentException("bad png chunk");
            String type = new String(d, i + 4, 4, StandardCharsets.US_ASCII);
            if (!PNG_DROP.contains(type)) out.write(d, i, 12 + len);
            i += 12 + len;
            if ("IEND".equals(type)) break;
        }
        return out.toByteArray();
    }

    static byte[] stripWebp(byte[] d) {
        if (d.length < 12) throw new IllegalArgumentException("not webp");
        ByteArrayOutputStream body = new ByteArrayOutputStream(d.length);
        body.write(d, 8, 4); // "WEBP"
        int i = 12;
        int vp8xFlagsPos = -1;
        while (i + 8 <= d.length) {
            String type = new String(d, i, 4, StandardCharsets.US_ASCII);
            int len = ByteBuffer.wrap(d, i + 4, 4).order(ByteOrder.LITTLE_ENDIAN).getInt();
            int padded = len + (len & 1);
            if (len < 0 || i + 8L + padded > d.length) throw new IllegalArgumentException("bad webp chunk");
            if (!type.equals("EXIF") && !type.equals("XMP ")) {
                if (type.equals("VP8X")) vp8xFlagsPos = body.size() + 8;
                body.write(d, i, 8 + padded);
            }
            i += 8 + padded;
        }
        byte[] b = body.toByteArray();
        if (vp8xFlagsPos >= 0 && vp8xFlagsPos < b.length) b[vp8xFlagsPos] &= (byte) ~0x0C; // EXIF(0x08)·XMP(0x04) 플래그 해제
        ByteBuffer out = ByteBuffer.allocate(8 + b.length).order(ByteOrder.LITTLE_ENDIAN);
        out.put("RIFF".getBytes(StandardCharsets.US_ASCII)).putInt(b.length).put(b);
        return out.array();
    }
}

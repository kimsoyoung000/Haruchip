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
 *   <li>GIF : 위치정보 표준이 없어 그대로</li>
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

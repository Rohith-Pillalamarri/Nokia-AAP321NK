#!/usr/bin/env python3
"""Extract the arm64 kernel Image from an AAP321NK OpenWrt factory.ubi.

The factory.ubi is a UBI image with volume 0 = kernel FIT (gzip'd Image + DTB)
and volume 1 = rootfs.  This pulls the static/dynamic kernel volume out of the
UBI PEBs, walks the FIT /images node, decompresses the kernel sub-image and
writes a plain arm64 Image suitable for the RAM hand-off kit (kit/owrt_Image).

usage: extract-ubi-kernel.py <factory.ubi> <out-Image>
"""
import gzip
import hashlib
import lzma
import os
import struct
import sys
import tempfile
import zlib

FDT_BEGIN_NODE, FDT_END_NODE, FDT_PROP, FDT_NOP, FDT_END = 1, 2, 3, 4, 9


def parse_fdt(b, off=0):
    if struct.unpack_from('>I', b, off)[0] != 0xd00dfeed:
        raise SystemExit('not an FDT at %#x' % off)
    off_struct, off_strings = struct.unpack_from('>II', b, off + 8)

    def cstr(p):
        e = b.index(b'\0', p)
        return b[p:e].decode('utf-8', 'replace')

    def node(p):
        if struct.unpack_from('>I', b, p)[0] != FDT_BEGIN_NODE:
            raise SystemExit('bad FDT node token at %#x' % p)
        p += 4
        name = cstr(p)
        p = (p + len(name) + 1 + 3) & ~3
        props, kids = {}, []
        while True:
            tok = struct.unpack_from('>I', b, p)[0]
            if tok == FDT_PROP:
                ln, noff = struct.unpack_from('>II', b, p + 4)
                props[cstr(off_strings + noff)] = b[p + 12:p + 12 + ln]
                p += 12 + ((ln + 3) & ~3)
            elif tok == FDT_BEGIN_NODE:
                kid, p = node(p)
                kids.append(kid)
            elif tok == FDT_END_NODE:
                return {'name': name, 'props': props, 'children': kids}, p + 4
            elif tok == FDT_NOP:
                p += 4
            else:
                raise SystemExit('bad FDT token %#x at %#x' % (tok, p))

    return node(off + off_struct)[0]


def txt(props, key):
    v = props.get(key)
    return v.rstrip(b'\0').decode('utf-8', 'replace') if v is not None else ''


def decompress(data, how):
    if how in ('', 'none'):
        return data
    if how == 'gzip':
        return gzip.decompress(data)
    if how == 'zlib':
        return zlib.decompress(data)
    if how == 'lzma':
        return lzma.decompress(data)
    raise SystemExit('unsupported FIT compression %r' % how)


def extract_ubi_volume0(path, peb_size=128 * 1024):
    data = open(path, 'rb').read()
    blocks = {}
    for i in range(len(data) // peb_size):
        off = i * peb_size
        if data[off:off + 4] != b'UBI#':
            continue
        vid_hdr_off, data_off = struct.unpack_from('>II', data, off + 16)
        vid = data[off + vid_hdr_off:off + vid_hdr_off + 64]
        if vid[:4] != b'UBI!':
            continue
        vol_id, lnum = struct.unpack_from('>II', vid, 8)
        if vol_id != 0:
            continue
        blocks[lnum] = data[off + data_off:off + peb_size]
    if not blocks:
        raise SystemExit('no UBI volume 0 kernel blocks found in %s' % path)
    return b''.join(blocks[k] for k in sorted(blocks))


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    ubi_path, out_path = sys.argv[1], sys.argv[2]
    fit = extract_ubi_volume0(ubi_path)
    if fit[:4] != b'\xd0\x0d\xfe\xed':
        off = fit.find(b'\xd0\x0d\xfe\xed')
        if off < 0:
            raise SystemExit('no FIT found in UBI kernel volume')
        fit = fit[off:]
    root = parse_fdt(fit, 0)

    def child(node, name):
        for k in node['children']:
            if k['name'].split('@')[0] == name:
                return k
        return None

    images = child(root, 'images')
    if images is None:
        raise SystemExit('FIT has no /images node')
    chosen = None
    for im in images['children']:
        p = im['props']
        if txt(p, 'type') == 'kernel' and 'data' in p:
            chosen = p
            break
    if chosen is None:
        for im in images['children']:
            p = im['props']
            if 'data' in p:
                chosen = p
                break
    if chosen is None:
        raise SystemExit('FIT has no inline-data kernel sub-image')
    img = decompress(chosen['data'], txt(chosen, 'compression'))
    if img[0x38:0x3c] != b'ARM\x64':
        raise SystemExit('extracted payload is not an arm64 Image')
    open(out_path, 'wb').write(img)
    print('extracted %d bytes -> %s (md5 %s)' % (
        len(img), out_path, hashlib.md5(img).hexdigest()))


if __name__ == '__main__':
    main()

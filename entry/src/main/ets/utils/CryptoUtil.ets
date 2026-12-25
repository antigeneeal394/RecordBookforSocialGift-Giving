/**
 * 纯 ArkTS 实现的 SHA-256 哈希与加盐 PIN 校验工具（零三方依赖，适配隐私锁）
 */
export class CryptoUtil {
  private static readonly K: number[] = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
  ];

  private static utf8Encode(input: string): number[] {
    const bytes: number[] = [];
    for (let i: number = 0; i < input.length; i++) {
      let code: number = input.charCodeAt(i);
      if (code < 0x80) {
        bytes.push(code);
      } else if (code < 0x800) {
        bytes.push(0xc0 | (code >> 6));
        bytes.push(0x80 | (code & 0x3f));
      } else if (code >= 0xd800 && code <= 0xdbff) {
        if (i + 1 < input.length) {
          const next: number = input.charCodeAt(i + 1);
          if (next >= 0xdc00 && next <= 0xdfff) {
            const point: number = 0x10000 + (((code - 0xd800) << 10) | (next - 0xdc00));
            bytes.push(0xf0 | (point >> 18));
            bytes.push(0x80 | ((point >> 12) & 0x3f));
            bytes.push(0x80 | ((point >> 6) & 0x3f));
            bytes.push(0x80 | (point & 0x3f));
            i++;
          } else {
            bytes.push(0xef, 0xbf, 0xbd);
          }
        } else {
          bytes.push(0xef, 0xbf, 0xbd);
        }
      } else if (code >= 0xdc00 && code <= 0xdfff) {
        bytes.push(0xef, 0xbf, 0xbd);
      } else {
        bytes.push(0xe0 | (code >> 12));
        bytes.push(0x80 | ((code >> 6) & 0x3f));
        bytes.push(0x80 | (code & 0x3f));
      }
    }
    return bytes;
  }

  private static rotr(x: number, n: number): number {
    return (x >>> n) | (x << (32 - n));
  }

  static sha256Hex(input: string): string {
    const msg: number[] = CryptoUtil.utf8Encode(input);
    const bitLen: number = msg.length * 8;
    msg.push(0x80);
    while ((msg.length % 64) !== 56) {
      msg.push(0);
    }
    const highBits: number = Math.floor(bitLen / 0x100000000);
    const lowBits: number = bitLen >>> 0;
    msg.push((highBits >>> 24) & 0xff);
    msg.push((highBits >>> 16) & 0xff);
    msg.push((highBits >>> 8) & 0xff);
    msg.push(highBits & 0xff);
    msg.push((lowBits >>> 24) & 0xff);
    msg.push((lowBits >>> 16) & 0xff);
    msg.push((lowBits >>> 8) & 0xff);
    msg.push(lowBits & 0xff);

    let h0: number = 0x6a09e667;
    let h1: number = 0xbb67ae85;
    let h2: number = 0x3c6ef372;
    let h3: number = 0xa54ff53a;
    let h4: number = 0x510e527f;
    let h5: number = 0x9b05688c;
    let h6: number = 0x1f83d9ab;
    let h7: number = 0x5be0cd19;

    const w: number[] = new Array<number>(64);
    for (let offset: number = 0; offset < msg.length; offset += 64) {
      for (let i: number = 0; i < 16; i++) {
        const j: number = offset + i * 4;
        w[i] = ((msg[j] << 24) | (msg[j + 1] << 16) | (msg[j + 2] << 8) | msg[j + 3]) >>> 0;
      }
      for (let i: number = 16; i < 64; i++) {
        const s0: number = (CryptoUtil.rotr(w[i - 15], 7) ^ CryptoUtil.rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3)) >>> 0;
        const s1: number = (CryptoUtil.rotr(w[i - 2], 17) ^ CryptoUtil.rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10)) >>> 0;
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) >>> 0;
      }

      let a: number = h0;
      let b: number = h1;
      let c: number = h2;
      let d: number = h3;
      let e: number = h4;
      let f: number = h5;
      let g: number = h6;
      let h: number = h7;

      for (let i: number = 0; i < 64; i++) {
        const S1: number = (CryptoUtil.rotr(e, 6) ^ CryptoUtil.rotr(e, 11) ^ CryptoUtil.rotr(e, 25)) >>> 0;
        const ch: number = ((e & f) ^ ((~e) & g)) >>> 0;
        const temp1: number = (h + S1 + ch + CryptoUtil.K[i] + w[i]) >>> 0;
        const S0: number = (CryptoUtil.rotr(a, 2) ^ CryptoUtil.rotr(a, 13) ^ CryptoUtil.rotr(a, 22)) >>> 0;
        const maj: number = ((a & b) ^ (a & c) ^ (b & c)) >>> 0;
        const temp2: number = (S0 + maj) >>> 0;

        h = g;
        g = f;
        f = e;
        e = (d + temp1) >>> 0;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) >>> 0;
      }

      h0 = (h0 + a) >>> 0;
      h1 = (h1 + b) >>> 0;
      h2 = (h2 + c) >>> 0;
      h3 = (h3 + d) >>> 0;
      h4 = (h4 + e) >>> 0;
      h5 = (h5 + f) >>> 0;
      h6 = (h6 + g) >>> 0;
      h7 = (h7 + h) >>> 0;
    }

    const digestWords: number[] = [h0, h1, h2, h3, h4, h5, h6, h7];
    let hex: string = '';
    for (let i: number = 0; i < digestWords.length; i++) {
      hex += digestWords[i].toString(16).padStart(8, '0');
    }
    return hex;
  }

  static hashPin(pin: string, salt: string): string {
    return CryptoUtil.sha256Hex(`liji_v1:${salt}:${pin}`);
  }

  static verifyPin(pin: string, salt: string, expectedHash: string): boolean {
    if (pin.length === 0 || expectedHash.length === 0) {
      return false;
    }
    const actual: string = CryptoUtil.hashPin(pin, salt);
    if (actual.length !== expectedHash.length) {
      return false;
    }
    let diff: number = 0;
    for (let i: number = 0; i < actual.length; i++) {
      diff |= actual.charCodeAt(i) ^ expectedHash.charCodeAt(i);
    }
    return diff === 0;
  }

  static generateChallengeBytes(length: number = 16): Uint8Array {
    const arr: Uint8Array = new Uint8Array(length);
    for (let i: number = 0; i < length; i++) {
      arr[i] = Math.floor(Math.random() * 256);
    }
    return arr;
  }
}

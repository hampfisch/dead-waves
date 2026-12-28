// Writes the gloved hands of the gun session as models. Run: node tools/export_gun_hands.mjs GUN_SESSION_FOLDER
import fs from 'node:fs'; import path from 'node:path'; import { pathToFileURL } from 'node:url';
const src = path.resolve(process.argv[2]), out = path.resolve(import.meta.dirname, '../assets/models/guns');
const { hands } = await import(pathToFileURL(path.join(src, 'src/organic.js')));
for (const id of ['m40', 'm82', 'mg42', 'bar', 'uzi']) {
  const J = { asset: { version: '2.0' }, scene: 0, scenes: [{ nodes: [0, 1] }], nodes: [], meshes: [], materials: [
    { name: 'glove', pbrMetallicRoughness: { baseColorTexture: { index: 0 }, metallicRoughnessTexture: { index: 1 } }, normalTexture: { index: 2 } }, { name: 'sleeve', pbrMetallicRoughness: { metallicFactor: 0, roughnessFactor: .95 } }],
    images: ['color', 'orm', 'normal'].map(n => ({ uri: `textures/leather_${n}.png` })), textures: [0, 1, 2].map(source => ({ source, sampler: 0 })), samplers: [{ wrapS: 10497, wrapT: 10497 }], accessors: [], bufferViews: [], buffers: [] };
  const bin = []; let off = 0, tris = 0;
  const acc = (arr, type, componentType, extra) => { const b = Buffer.from(arr.buffer, arr.byteOffset, arr.byteLength); J.bufferViews.push({ buffer: 0, byteOffset: off, byteLength: b.length }); bin.push(b); off += b.length; J.accessors.push({ bufferView: J.bufferViews.length - 1, componentType, count: arr.length / { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 }[type], type, ...extra }); return J.accessors.length - 1; };
  hands(id).forEach((h, n) => { const primitives = ['glove', 'sleeve'].map((k, m) => {
      const g = h[k]; g.scale(.001, .001, .001); g.computeBoundingBox(); const p = g.attributes.position, c = g.attributes.color.array, c4 = new Uint8Array(p.count * 4).fill(255);
      for (let i = 0; i < p.count; i++) for (let q = 0; q < 3; q++) c4[i * 4 + q] = Math.min(255, c[i * 3 + q] * 255 + .5);
      const index = g.index ? Uint32Array.from(g.index.array) : Uint32Array.from({ length: p.count }, (_, i) => i); tris += index.length / 3;
      return { material: m, indices: acc(index, 'SCALAR', 5125), attributes: { POSITION: acc(new Float32Array(p.array), 'VEC3', 5126, { min: g.boundingBox.min.toArray(), max: g.boundingBox.max.toArray() }), NORMAL: acc(new Float32Array(g.attributes.normal.array), 'VEC3', 5126), TEXCOORD_0: acc(new Float32Array(g.attributes.uv.array), 'VEC2', 5126), COLOR_0: acc(c4, 'VEC4', 5121, { normalized: true }) } }; });
    J.meshes.push({ name: ['right', 'left'][n], primitives }); J.nodes.push({ name: ['right_hand', 'left_hand'][n], mesh: n }); });
  J.buffers.push({ byteLength: off }); let j = Buffer.from(JSON.stringify(J)); j = Buffer.concat([j, Buffer.alloc((4 - j.length % 4) % 4, 32)]);
  const h = Buffer.alloc(20), b = Buffer.alloc(8); [0x46546c67, 2, 28 + j.length + off, j.length, 0x4e4f534a].forEach((v, i) => h.writeUInt32LE(v, i * 4)); b.writeUInt32LE(off, 0); b.writeUInt32LE(0x004e4942, 4);
  fs.writeFileSync(path.join(out, `${id}_hands.glb`), Buffer.concat([h, j, b, ...bin])); console.log(id, 'hands', tris, 'triangles');
}

// Candidate-only mesh simplification. Never modifies production assets.
import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { simplify } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
const [input, outdir] = process.argv.slice(2);
if (!input || !outdir) throw new Error('Usage: optimize_free_operator.mjs INPUT OUTPUT_DIR');
await MeshoptSimplifier.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const digest = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const source = await fs.readFile(input);
const read = async () => io.readBinary(new Uint8Array(source));
function inspect(doc) {
  const root = doc.getRoot();
  const primitives = root.listMeshes().flatMap(m => m.listPrimitives());
  const triangles = primitives.reduce((sum,p) => {
    if (p.getMode() !== 4) throw new Error('Unexpected primitive mode');
    return sum + (p.getIndices() || p.getAttribute('POSITION')).getCount() / 3;
  },0);
  const skins = root.listSkins().map(s => ({
    joints:s.listJoints().map(j=>j.getName()),
    binds:s.getInverseBindMatrices() ? digest(Buffer.from(s.getInverseBindMatrices().getArray().buffer)) : null
  }));
  const animations = root.listAnimations().map(a => ({
    name:a.getName(), channels:a.listChannels().map(c=>({
      node:c.getTargetNode()?.getName(), path:c.getTargetPath(),
      interpolation:c.getSampler()?.getInterpolation(),
      input:c.getSampler()?.getInput()?.getCount(),
      output:c.getSampler()?.getOutput()?.getCount()
    })).sort((a,b)=>JSON.stringify(a).localeCompare(JSON.stringify(b)))
  }));
  let skinned = 0;
  for (const p of primitives) {
    const n = p.getAttribute('POSITION').getCount();
    const joints = p.getAttribute('JOINTS_0'), weights = p.getAttribute('WEIGHTS_0');
    if (!!joints !== !!weights) throw new Error('Incomplete vertex skin attributes');
    if (joints) {
      skinned++;
      if (joints.getCount() !== n || weights.getCount() !== n) throw new Error('Skin accessor count mismatch');
      const values = weights.getArray(), indices = joints.getArray();
      for (let i=0;i<values.length;i+=4) {
        if (Array.from(values.subarray(i,i+4)).some(v=>!Number.isFinite(v)||v<0) ||
            values[i]+values[i+1]+values[i+2]+values[i+3] <= 0) throw new Error('Invalid vertex weights');
      }
      if (Array.from(indices).some(v=>v<0||v>=skins[0].joints.length)) throw new Error('Invalid joint index');
    }
  }
  return {triangles,meshes:root.listMeshes().length,primitives:primitives.length,
    skinned,materials:root.listMaterials().length,textures:root.listTextures().length,skins,animations};
}
const before=inspect(await read());
if (before.triangles!==106711 || before.skins.length!==1 || before.animations.length!==1) throw new Error('Unexpected audited source');
const reports=[];
for (const profile of [{name:'mobile-detail',ratio:.55,error:.003},{name:'mobile-balanced',ratio:.35,error:.008}]) {
  const doc=await read();
  await doc.transform(simplify({simplifier:MeshoptSimplifier,ratio:profile.ratio,error:profile.error,lockBorder:true}));
  const after=inspect(doc);
  if (JSON.stringify(before.skins)!==JSON.stringify(after.skins) ||
      JSON.stringify(before.animations)!==JSON.stringify(after.animations) ||
      before.skinned!==after.skinned || before.materials!==after.materials ||
      before.textures!==after.textures) throw new Error('Optimization changed rig, clips, or material coverage');
  if (after.triangles>=before.triangles) throw new Error('No geometry reduction');
  const output=path.join(outdir,profile.name+'.glb');
  await io.write(output,doc);
  const bytes=await fs.readFile(output);
  const roundtrip=inspect(await io.readBinary(new Uint8Array(bytes)));
  if(JSON.stringify(roundtrip)!==JSON.stringify(after)) throw new Error('Export roundtrip differs');
  reports.push({profile,triangles:after.triangles,primitives:after.primitives,meshes:after.meshes,
    reduction:1-after.triangles/before.triangles,bytes:bytes.length,sha256:digest(bytes)});
}
const report={sourceSha256:digest(source),sourceTriangles:before.triangles,sourcePrimitives:before.primitives,profiles:reports,
  credit:'S.W.A.T. Operator by Mateusz Woliński (jeandiz), CC BY 4.0; geometry simplified for Shadow Entry candidate testing.',
  status:'candidate only; visual, deformation and Godot import tests pending'};
await fs.writeFile(path.join(outdir,'optimization.json'),JSON.stringify(report,null,2));
console.log('MOBILE_OPTIMIZATION',JSON.stringify(report));

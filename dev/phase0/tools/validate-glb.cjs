const fs = require('node:fs');
const validator = require('gltf-validator');
(async () => {
  const [input, output] = process.argv.slice(2);
  if (!input || !output) throw new Error('usage: validate-glb input.glb report.json');
  const result = await validator.validateBytes(new Uint8Array(fs.readFileSync(input)), {uri: input, format:'glb'});
  fs.writeFileSync(output, JSON.stringify(result,null,2));
  if (result.issues.numErrors > 0) process.exitCode = 1;
})().catch(err=>{console.error(err);process.exitCode=1;});

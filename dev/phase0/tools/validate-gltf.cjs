const fs = require('node:fs');
const path = require('node:path');
const validator = require('gltf-validator');
(async()=>{
  const [input,output]=process.argv.slice(2);
  if(!input||!output) throw Error('input and report required');
  const root=fs.realpathSync(path.dirname(input));
  const result=await validator.validateBytes(new Uint8Array(fs.readFileSync(input)),{
    uri:path.basename(input),format:'gltf',
    externalResourceFunction: async uri=>{
      const decoded=decodeURIComponent(uri);
      if(path.isAbsolute(decoded)||decoded.includes('\\')||decoded.includes(':')||decoded.split('/').includes('..')) throw Error('unsafe resource');
      const file=fs.realpathSync(path.join(root,decoded));
      if(!file.startsWith(root+path.sep)) throw Error('resource escapes bundle');
      return new Uint8Array(fs.readFileSync(file));
    }
  });
  fs.writeFileSync(output,JSON.stringify(result,null,2));
  if(result.issues.numErrors) process.exitCode=1;
})().catch(e=>{console.error(e);process.exitCode=1});

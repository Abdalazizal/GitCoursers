'use strict';
const {createHash}=require('node:crypto');
async function hashStream(stream,max){const h=createHash('sha256');let size=0;for await(const raw of stream){if(!Buffer.isBuffer(raw)&&!(raw instanceof Uint8Array))throw Error('media_invalid_chunk');size+=raw.length;if(size>max)throw Error('media_size_exceeded');h.update(raw);}return {size,sha256:h.digest('hex')};}
module.exports={hashStream};

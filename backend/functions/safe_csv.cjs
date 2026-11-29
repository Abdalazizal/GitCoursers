'use strict';
// Quoting alone does not prevent a spreadsheet from interpreting formulas.
// Preserve the original value, prefix suspicious text, and double CSV quotes.
const formula=/^[\s\x00-\x20\x7f\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff]*[=+\-@＝＋－＠]/u;
const control=/^[\x00-\x1f\x7f]/u;
function cell(value){let text=String(value??'');if(formula.test(text)||control.test(text))text="'"+text;return '"'+text.replaceAll('"','""')+'"';}
module.exports={cell};

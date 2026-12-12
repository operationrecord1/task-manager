(function(root){
const months='Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split(' ');
function dateText(value){const s=value.replace(/\s+/g,' ').trim();const m=s.match(/\b(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s*(\d{1,2})(?:\s+(\d{4}))?\b/i);if(!m||+m[2]<1||+m[2]>31)return '';return months.find(x=>x.toLowerCase()===m[1].toLowerCase())+' '+Number(m[2])+(m[3]?' '+m[3]:'');}
function extract(lines,width){const anchors=lines.map(l=>{const id=l.text.match(/[\dNIli]{1,2}\s*-\s*[\dNIli]{4,7}\s*-\s*[\dNIli]{4,7}/);return id?{...l,text:id[0].replace(/\s/g,'')}:l._orderAnchor?l:null;}).filter(Boolean).sort((a,b)=>a.bbox.y0-b.bbox.y0);const orders=[],warnings=[];for(let i=0;i<anchors.length;i++){const a=anchors[i],bottom=anchors[i+1]?.bbox.y0??Infinity,row=lines.filter(l=>l.bbox.y0>=a.bbox.y0-12&&l.bbox.y0<bottom-12),time=row.find(l=>l.bbox.x0>width*.72&&/\d{1,2}:\d{2}\s*[ap]m\s*(PST|PDT)/i.test(l.text));if(!time){warnings.push('Check the timestamp for '+a.text.trim()+'.');}
const dateLine=time&&row.filter(l=>l.bbox.x0>width*.72&&l.bbox.x0<time.bbox.x1&&l.bbox.x1>=time.bbox.x0&&l.bbox.y0<=time.bbox.y0&&/Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec/i.test(l.text)).sort((x,y)=>y.bbox.y0-x.bbox.y0)[0];const date=dateLine?dateText(dateLine.text):'',tm=time?.text.match(/\d{1,2}:\d{2}\s*[ap]m\s*(PST|PDT)/i)?.[0]||'';
const item=row.find(l=>l.bbox.x0>a.bbox.x1&&l.bbox.x0<width*.65&&/^\d{10,14}$/.test(l.text.trim()));const title=row.filter(l=>l.bbox.x0>=(item?.bbox.x0??width*.30)-12&&l.bbox.x0<width*.65&&l.bbox.y0>a.bbox.y1+20&&l.bbox.y0<(item?.bbox.y0??a.bbox.y0+width*.055)&&!/^\d{10,14}$/.test(l.text.trim())).sort((x,y)=>x.bbox.y0-y.bbox.y0||x.bbox.x0-y.bbox.x0).map(l=>l.text.trim()).join(' ');
if(!/^\d{2}-\d{5}-\d{5}$/.test(a.text.trim()))warnings.push('Order ID '+a.text.trim()+' needs correction against the screenshot.');orders.push({order_number:a.text.trim(),product:title,order_date_text:[date,tm].filter(Boolean).join(' '),observed_time:tm});if(!date)warnings.push('Date is unclear for '+a.text.trim()+'. Read the right-hand date in the screenshot and enter it with '+(tm||'the time')+'.');if(!title)warnings.push('Check the title for '+a.text.trim()+'.');}
return {orders,warnings,review_required:true,method:'browser-ocr'};}
root.LocalOrders={extract,dateText};if(typeof module!=='undefined')module.exports=root.LocalOrders;
})(globalThis);



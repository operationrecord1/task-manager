/* Source timestamps stay in their displayed eBay timezone. Missing years require review. */
(function(root){
 const months=['jan','feb','mar','apr','may','jun','jul','aug','sep','oct','nov','dec'];
 function stamp(value,year){
  const m=String(value||'').trim().match(/^([A-Za-z]{3})\s*(\d{1,2})(?:,?\s+(\d{4}))?\s+(\d{1,2}):(\d{2})\s*(am|pm)\s+(PST|PDT|UTC|GMT)$/i);
  if(!m)return null;
  const month=months.indexOf(m[1].toLowerCase()),day=+m[2],y=+(m[3]||year),hour=+m[4],minute=+m[5];
  if(month<0||!Number.isInteger(y)||y<2000||y>2100||day<1||day>new Date(Date.UTC(y,month+1,0)).getUTCDate()||hour<1||hour>12||minute>59)return null;
  return Date.UTC(y,month,day,hour%12+(m[6].toLowerCase()==='pm'?12:0),minute)+({PST:8,PDT:7,UTC:0,GMT:0}[m[7].toUpperCase()])*3600000;
 }
 function compare(a,b){const x=stamp(a.order_date_text),y=stamp(b.order_date_text);return (x===null?Infinity:x)-(y===null?Infinity:y)||String(a.order_number).localeCompare(String(b.order_number));}
 function withYear(text,year){if(stamp(text,year)===null)throw new Error('Enter a valid order date and time, for example Dec 9 2026 7:18am PST.');return /\b\d{4}\b/.test(text)?text:text.replace(/^([A-Za-z]{3}\s*\d{1,2})/, '$1 '+year);}
 root.OrderTime={stamp,compare,withYear};
})(globalThis);

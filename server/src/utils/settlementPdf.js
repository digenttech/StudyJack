import PDFDocument from 'pdfkit';

const C = {
  ink: '#0F172A',
  muted: '#475569',
  subtle: '#64748B',
  border: '#CBD5E1',
  bgSoft: '#F8FAFC',
  bgSky: '#E0F2FE',
  primary: '#0284C7',
  darkHead: '#0C192C',
  success: '#047857',
  warn: '#B45309',
  danger: '#B91C1C',
};

const money = (n) =>
  `Rs. ${Number(n || 0).toLocaleString('en-IN', {
    minimumFractionDigits: 0,
    maximumFractionDigits: 2,
  })}`;

const fmtDt = (d) => {
  if (!d) return '—';
  const dt = new Date(d);
  if (Number.isNaN(dt.getTime())) return '—';
  return dt.toLocaleDateString('en-IN', { day: '2-digit', month: 'short', year: 'numeric' });
};

const fmtDtTime = (d) => {
  if (!d) return '—';
  const dt = new Date(d);
  if (Number.isNaN(dt.getTime())) return '—';
  return dt.toLocaleString('en-IN', {
    day: '2-digit',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
};

const collectBuffer = (doc, drawFn) =>
  new Promise((resolve, reject) => {
    const chunks = [];
    doc.on('data', (chunk) => chunks.push(chunk));
    doc.on('end', () => resolve(Buffer.concat(chunks)));
    doc.on('error', reject);
    drawFn(doc);
    doc.end();
  });

const drawHeaderBanner = (doc, { title, subtitle, rightTop, rightBottom }) => {
  const width = doc.page.width - doc.page.margins.left - doc.page.margins.right;
  const x = doc.page.margins.left;
  const y = doc.page.margins.top;

  doc.save();
  doc.roundedRect(x, y, width, 66, 6).fill(C.darkHead);
  doc.fillColor('#38BDF8').font('Helvetica-Bold').fontSize(9).text('OJD COMPUTER EDUCATION', x + 16, y + 12);
  doc.fillColor('#FFFFFF').font('Helvetica-Bold').fontSize(15).text(title, x + 16, y + 24);
  doc.fillColor('#CBD5E1').font('Helvetica').fontSize(8.5).text(subtitle, x + 16, y + 45);

  if (rightTop || rightBottom) {
    doc.fillColor('#38BDF8').font('Helvetica-Bold').fontSize(9.5).text(rightTop || '', x + width - 210, y + 16, {
      width: 194,
      align: 'right',
    });
    doc.fillColor('#E2E8F0').font('Helvetica').fontSize(8.5).text(rightBottom || '', x + width - 210, y + 32, {
      width: 194,
      align: 'right',
    });
  }
  doc.restore();
  return y + 80;
};

const drawKeyValueBox = (doc, x, y, w, title, pairs) => {
  const rowH = 17;
  const h = 30 + pairs.length * rowH + 8;
  doc.save();
  doc.roundedRect(x, y, w, h, 5).fillAndStroke(C.bgSoft, C.border);
  doc.fillColor(C.primary).font('Helvetica-Bold').fontSize(9).text(title.toUpperCase(), x + 12, y + 10);
  doc.moveTo(x + 12, y + 24).lineTo(x + w - 12, y + 24).strokeColor(C.border).lineWidth(0.6).stroke();

  let cy = y + 32;
  for (const [label, value] of pairs) {
    doc.fillColor(C.subtle).font('Helvetica').fontSize(8.5).text(label, x + 12, cy, { width: 112 });
    doc.fillColor(C.ink).font('Helvetica-Bold').fontSize(8.5).text(String(value || '—'), x + 126, cy, {
      width: w - 138,
      ellipsis: true,
    });
    cy += rowH;
  }
  doc.restore();
  return y + h;
};

export const buildSingleSettlementPdfBuffer = ({ transaction, feePayment }) => {
  const doc = new PDFDocument({ size: 'A4', margin: 36 });
  const fp = feePayment || {};
  const tx = transaction || {};

  const receiptNo = fp.receiptNo || tx.receiptNo || '—';
  const txnRef = tx.txnRef || receiptNo;
  const modeLabel = [fp.paymentMode || tx.paymentMode || 'Cash', fp.gatewayMethod || tx.gatewayMethod]
    .filter(Boolean)
    .join(' · ')
    .toUpperCase();
  const transactionId = fp.transactionId || tx.transactionId || fp.razorpayPaymentId || tx.razorpayPaymentId || '—';
  const orderId = fp.razorpayOrderId || tx.razorpayOrderId || '—';
  const gross = Number(fp.totalAmount ?? tx.totalAmount ?? 0);
  const feePrincipal = Number(fp.amountPaid ?? tx.amount ?? gross);
  const caution = Number(fp.cautionFee ?? tx.cautionFee ?? 0);
  const book = Number(fp.bookFee ?? tx.bookFee ?? 0);
  const tax = Number(fp.taxAmount ?? tx.taxAmount ?? 0);
  const gatewayFee = Number(fp.gatewayFee ?? tx.gatewayFee ?? 0);
  const gatewayTax = Number(fp.gatewayTax ?? tx.gatewayTax ?? 0);
  const settledAmount = Number(
    (fp.settledAmount ?? tx.settledAmount) || Math.max(0, gross - gatewayFee - gatewayTax)
  );
  const settlementStatus = fp.settlementStatus || tx.settlementStatus || 'Settled';
  const settlementId = fp.settlementId || tx.settlementId || '—';
  const settlementUtr = fp.settlementUtr || tx.settlementUtr || '—';
  const paidDate = fp.receivedDate || tx.paidAt || tx.createdAt;
  const settledAt = fp.settledAt || tx.settledAt || paidDate;

  return collectBuffer(doc, () => {
    const x = doc.page.margins.left;
    const width = doc.page.width - doc.page.margins.left - doc.page.margins.right;

    let y = drawHeaderBanner(doc, {
      title: 'FEE RECEIPT & SETTLEMENT STATEMENT',
      subtitle: 'A Unit of OJD IT Consulting Private Limited · Verified Financial Ledger Record',
      rightTop: `Receipt: ${receiptNo}`,
      rightBottom: `Ref: ${txnRef} · ${fmtDt(paidDate)}`,
    });

    const colGap = 14;
    const colW = (width - colGap) / 2;

    const leftBottom = drawKeyValueBox(doc, x, y, colW, 'Student & Course Details', [
      ['Student Name', fp.student?.name || fp.studentName || tx.studentName],
      ['Student Code', fp.studentCode || tx.studentCode],
      ['Mobile No', fp.mobile || tx.mobile || fp.student?.mobile],
      ['Centre / Branch', fp.centre?.name || tx.centre?.name || 'Head Office'],
      ['Course Name', fp.course?.name || fp.courseName || tx.courseName],
      ['Fee Purpose', fp.feeType || tx.feeType],
      ['Paid Date', fmtDtTime(paidDate)],
    ]);

    const rightBottom = drawKeyValueBox(doc, x + colW + colGap, y, colW, 'Gateway & Transaction Info', [
      ['Payment Mode', modeLabel],
      ['Transaction ID', transactionId],
      ['Order ID', orderId],
      ['Payment Status', fp.paymentStatus || tx.status || 'Paid'],
      ['Settlement Status', settlementStatus],
      ['Settlement ID', settlementId],
      ['Bank UTR / Ref', settlementUtr],
    ]);

    y = Math.max(leftBottom, rightBottom) + 18;

    // Settlement Breakdown Table
    doc.fillColor(C.ink).font('Helvetica-Bold').fontSize(10.5).text('SETTLEMENT & FEE BREAKDOWN', x, y);
    y += 16;

    const couponCode = fp.couponCode || tx.couponCode || '';
    const couponDiscount = Number(fp.couponDiscount ?? tx.couponDiscount ?? 0);

    const tableRows = [
      ['Particulars', 'Description', 'Amount'],
      [`${fp.feeType || tx.feeType || 'Course'} Fee`, `Course: ${fp.courseName || tx.courseName || 'Course'}`, money(feePrincipal)],
      ...(couponDiscount > 0
        ? [[`Coupon Discount (${couponCode || 'PROMO'})`, 'Promo / coupon discount applied', `- ${money(couponDiscount)}`]]
        : []),
      ['Caution / Security Deposit', 'Refundable security component (if applicable)', money(caution)],
      ['Study Material / Book Fee', 'Books & learning materials', money(book)],
      [`Service Tax / GST (${fp.serviceTaxRate || 0}%)`, 'Applicable tax on fee component', money(tax)],
      ['Gross Amount Collected', 'Total amount paid by student / payer', money(gross)],
      ['Less: Payment Gateway Fee', 'Razorpay / payment processing charge', `- ${money(gatewayFee)}`],
      ['Less: Tax on Gateway Fee', 'GST on processing fee', `- ${money(gatewayTax)}`],
      ['NET SETTLED AMOUNT', `Credited / Payable to Institute (${settlementStatus})`, money(settledAmount)],
    ];

    const colWidths = [180, width - 280, 100];
    tableRows.forEach((row, idx) => {
      const isHead = idx === 0;
      const isGross = row[0] === 'Gross Amount Collected';
      const isFinal = idx === tableRows.length - 1;
      const rH = isHead || isFinal ? 24 : 21;

      doc.save();
      if (isHead) doc.rect(x, y, width, rH).fill(C.darkHead);
      else if (isFinal) doc.rect(x, y, width, rH).fill(C.bgSky);
      else if (isGross) doc.rect(x, y, width, rH).fill('#F1F5F9');
      else if (idx % 2 === 1) doc.rect(x, y, width, rH).fill('#FFFFFF');
      else doc.rect(x, y, width, rH).fill(C.bgSoft);

      doc.rect(x, y, width, rH).strokeColor(C.border).lineWidth(0.5).stroke();

      const textColor = isHead ? '#FFFFFF' : isFinal ? C.primary : C.ink;
      const fontName = isHead || isGross || isFinal ? 'Helvetica-Bold' : 'Helvetica';
      const fontSize = isFinal ? 9.5 : 8.5;

      doc.fillColor(textColor).font(fontName).fontSize(fontSize);
      doc.text(row[0], x + 10, y + 6, { width: colWidths[0] - 12 });
      doc.fillColor(isHead ? '#E2E8F0' : C.muted).font(isHead ? 'Helvetica-Bold' : 'Helvetica').fontSize(8.2);
      doc.text(row[1], x + colWidths[0] + 6, y + 6, { width: colWidths[1] - 10, ellipsis: true });
      doc.fillColor(textColor).font(fontName).fontSize(fontSize);
      doc.text(row[2], x + colWidths[0] + colWidths[1], y + 6, { width: colWidths[2] - 10, align: 'right' });
      doc.restore();
      y += rH;
    });

    y += 18;

    // Balance & Settlement Metadata Strip
    doc.save();
    doc.roundedRect(x, y, width, 54, 5).fillAndStroke(C.bgSoft, C.border);
    const balAfter = fp.outstandingAfter !== undefined ? money(fp.outstandingAfter) : '—';
    doc.fillColor(C.subtle).font('Helvetica').fontSize(8.5).text('Remaining Course Tuition Balance After Payment', x + 14, y + 11);
    doc.fillColor(C.ink).font('Helvetica-Bold').fontSize(12).text(balAfter, x + 14, y + 25);

    doc.fillColor(C.subtle).font('Helvetica').fontSize(8.5).text('Settlement Date & Processed By', x + width - 250, y + 11, {
      width: 236,
      align: 'right',
    });
    doc.fillColor(C.ink).font('Helvetica-Bold').fontSize(9.5).text(
      `${fmtDt(settledAt)} · ${fp.createdByName || tx.createdByName || 'Online Portal'}`,
      x + width - 250,
      y + 27,
      { width: 236, align: 'right' }
    );
    doc.restore();

    y += 74;
    doc.fillColor(C.subtle).font('Helvetica').fontSize(8).text(
      'Note: 1) Fee once paid is non-refundable as per institute policy. 2) Razorpay settlements are subject to T+2 banking cycles. 3) This is a computer-generated Receipt & Settlement Advice requiring no physical signature.',
      x,
      y,
      { width }
    );
  });
};

export const buildBatchSettlementPdfBuffer = ({
  transactions = [],
  filters = {},
  generatedBy = 'Admin',
  title = 'PAYMENT & SETTLEMENT STATEMENT',
}) => {
  const doc = new PDFDocument({ size: 'A4', layout: 'landscape', margin: 28 });

  return collectBuffer(doc, () => {
    const x = doc.page.margins.left;
    const width = doc.page.width - doc.page.margins.left - doc.page.margins.right;

    const filterParts = [];
    if (filters.from || filters.to) filterParts.push(`Period: ${filters.from || 'Start'} to ${filters.to || 'Today'}`);
    if (filters.paymentMode) filterParts.push(`Mode: ${filters.paymentMode}`);
    if (filters.settlementStatus) filterParts.push(`Settlement: ${filters.settlementStatus}`);
    if (filters.studentCode) filterParts.push(`Student: ${filters.studentCode}`);
    const filterSummary = filterParts.length ? filterParts.join(' · ') : 'All Recorded Transactions';

    let y = drawHeaderBanner(doc, {
      title,
      subtitle: `OJD IT Consulting Pvt. Ltd. · ${filterSummary}`,
      rightTop: `${transactions.length} Transaction${transactions.length === 1 ? '' : 's'}`,
      rightBottom: `Generated ${fmtDtTime(new Date())} by ${generatedBy}`,
    });

    const totals = transactions.reduce(
      (acc, t) => {
        const gross = Number(t.totalAmount || 0);
        const fees = Number(t.gatewayFee || 0) + Number(t.gatewayTax || 0);
        const net = Number(t.settledAmount || (t.status === 'Paid' ? Math.max(0, gross - fees) : 0));
        if (t.status === 'Paid') {
          acc.paidCount += 1;
          acc.gross += gross;
          acc.fees += fees;
          acc.net += net;
        }
        return acc;
      },
      { paidCount: 0, gross: 0, fees: 0, net: 0 }
    );

    // 4 Metric Boxes
    const boxGap = 10;
    const boxW = (width - boxGap * 3) / 4;
    const cards = [
      ['Paid Transactions', `${totals.paidCount} / ${transactions.length}`],
      ['Gross Fee Collected', money(totals.gross)],
      ['Gateway Fee + GST', money(totals.fees)],
      ['Net Settled Amount', money(totals.net)],
    ];
    cards.forEach(([label, val], idx) => {
      const bx = x + idx * (boxW + boxGap);
      doc.save();
      doc.roundedRect(bx, y, boxW, 44, 5).fillAndStroke(idx === 3 ? C.bgSky : C.bgSoft, C.border);
      doc.fillColor(C.subtle).font('Helvetica').fontSize(8).text(label.toUpperCase(), bx + 10, y + 8);
      doc.fillColor(idx === 3 ? C.primary : C.ink).font('Helvetica-Bold').fontSize(12).text(val, bx + 10, y + 22);
      doc.restore();
    });
    y += 58;

    const cols = [
      { label: '#', w: 22, align: 'left' },
      { label: 'Date', w: 58, align: 'left' },
      { label: 'Receipt / Txn', w: 72, align: 'left' },
      { label: 'Student', w: 92, align: 'left' },
      { label: 'Course & Type', w: 94, align: 'left' },
      { label: 'Mode', w: 66, align: 'left' },
      { label: 'Transaction ID', w: 112, align: 'left' },
      { label: 'Gross', w: 58, align: 'right' },
      { label: 'Fee+Tax', w: 50, align: 'right' },
      { label: 'Net Settled', w: 62, align: 'right' },
      { label: 'Settlement Ref', w: width - (22 + 58 + 72 + 92 + 94 + 66 + 112 + 58 + 50 + 62), align: 'left' },
    ];

    const drawTableHeader = (topY) => {
      doc.save();
      doc.rect(x, topY, width, 22).fill(C.darkHead);
      let cx = x;
      doc.fillColor('#FFFFFF').font('Helvetica-Bold').fontSize(7.5);
      for (const col of cols) {
        doc.text(col.label, cx + 4, topY + 7, { width: col.w - 8, align: col.align });
        cx += col.w;
      }
      doc.restore();
      return topY + 22;
    };

    y = drawTableHeader(y);
    const maxY = doc.page.height - doc.page.margins.bottom - 34;

    if (transactions.length === 0) {
      doc.save();
      doc.rect(x, y, width, 28).fillAndStroke(C.bgSoft, C.border);
      doc.fillColor(C.muted).font('Helvetica').fontSize(9).text('No matching payment or settlement records found.', x + 12, y + 9);
      doc.restore();
      return;
    }

    transactions.forEach((t, idx) => {
      if (y + 22 > maxY) {
        doc.addPage({ size: 'A4', layout: 'landscape', margin: 28 });
        y = drawTableHeader(doc.page.margins.top);
      }

      const rowH = 22;
      const fees = Number(t.gatewayFee || 0) + Number(t.gatewayTax || 0);
      const net = Number(t.settledAmount || (t.status === 'Paid' ? Math.max(0, Number(t.totalAmount || 0) - fees) : 0));
      const modeStr = [t.paymentMode, t.gatewayMethod].filter(Boolean).join(' · ');
      const stlRef = t.settlementUtr || t.settlementId || t.settlementStatus || '—';

      const vals = [
        String(idx + 1),
        fmtDt(t.paidAt || t.createdAt),
        `${t.receiptNo || '—'}`,
        `${t.studentCode} ${t.studentName}`,
        `${t.courseName} (${t.feeType})`,
        modeStr || 'Cash',
        t.transactionId || t.txnRef || '—',
        money(t.totalAmount),
        money(fees),
        money(net),
        `${t.settlementStatus || t.status}${stlRef && stlRef !== t.settlementStatus ? ` · ${stlRef}` : ''}`,
      ];

      doc.save();
      doc.rect(x, y, width, rowH).fill(idx % 2 === 0 ? '#FFFFFF' : C.bgSoft);
      doc.rect(x, y, width, rowH).strokeColor(C.border).lineWidth(0.4).stroke();

      let cx = x;
      cols.forEach((col, cIdx) => {
        doc.fillColor(cIdx === 9 ? C.primary : C.ink).font(cIdx === 2 || cIdx === 9 ? 'Helvetica-Bold' : 'Helvetica').fontSize(7.2);
        doc.text(vals[cIdx], cx + 4, y + 7, { width: col.w - 8, align: col.align, ellipsis: true, lineBreak: false });
        cx += col.w;
      });
      doc.restore();
      y += rowH;
    });

    // Totals Footer Row
    if (y + 24 > maxY) {
      doc.addPage({ size: 'A4', layout: 'landscape', margin: 28 });
      y = doc.page.margins.top;
    }
    doc.save();
    doc.rect(x, y, width, 24).fillAndStroke(C.bgSky, C.border);
    let cx = x;
    cols.forEach((col, cIdx) => {
      let text = '';
      if (cIdx === 3) text = 'TOTALS (PAID)';
      else if (cIdx === 7) text = money(totals.gross);
      else if (cIdx === 8) text = money(totals.fees);
      else if (cIdx === 9) text = money(totals.net);
      if (text) {
        doc.fillColor(C.darkHead).font('Helvetica-Bold').fontSize(8);
        doc.text(text, cx + 4, y + 7, { width: col.w - 8, align: col.align });
      }
      cx += col.w;
    });
    doc.restore();
  });
};


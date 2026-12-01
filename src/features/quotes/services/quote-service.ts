import jsPDF from 'jspdf'
import { supabase } from '@/lib/supabase'
import type { StoreSettings } from '@/features/settings/services/settings-service'
import type { QuoteCustomer } from '../schemas/quote-schema'

export interface QuoteItem {
  id: string
  productId?: string | null
  name: string
  description?: string
  imageUrl?: string | null
  unitPrice: number
  quantity: number
  total: number
}

export interface SavedQuoteItem {
  id: string
  quote_id: string
  product_id: string | null
  product_name: string
  description: string
  quantity: number
  unit_price: number
  total: number
}

export interface SavedQuote {
  id: string
  quote_number: string
  created_by: string
  customer_name: string
  customer_email: string
  customer_phone: string
  total: number
  valid_until: string
  created_at: string
  updated_at: string
  quote_items: SavedQuoteItem[]
}

const colors = {
  nightBlue: '#001D39',
  technologyBlue: '#0A4174',
  limeGreen: '#39E600',
  electricBlue: '#1677FF',
  white: '#FFFFFF',
  softGray: '#F3F6FA',
  border: '#DCE4ED',
  muted: '#64748B',
  text: '#172B4D',
}

const page = {
  width: 210,
  height: 297,
  margin: 14,
  footerY: 282,
  contentBottom: 273,
}

async function getStoreSettings(): Promise<StoreSettings> {
  const { data, error } = await supabase
    .from('settings')
    .select('value')
    .eq('key', 'store_settings')
    .single()

  if (error || !data) {
    return {
      store_name: 'Mi Tienda',
      store_address: '',
      store_phone: '',
      store_email: '',
      store_logo: '',
      store_identification: '',
      currency: 'COP',
      tax_rate: 0,
    }
  }

  return data.value as StoreSettings
}

function getDateOnly(date: Date): string {
  const year = date.getFullYear()
  const month = String(date.getMonth() + 1).padStart(2, '0')
  const day = String(date.getDate()).padStart(2, '0')
  return `${year}-${month}-${day}`
}

export async function getRecentQuotes(): Promise<SavedQuote[]> {
  const { data, error } = await supabase
    .from('quotes')
    .select('*, quote_items(*)')
    .order('updated_at', { ascending: false })
    .limit(5)

  if (error) throw error
  return (data || []) as SavedQuote[]
}

export async function saveQuote(input: {
  quoteId: string | null
  customer: QuoteCustomer
  items: QuoteItem[]
}): Promise<{ id: string; quote_number: string; valid_until: string }> {
  const validUntil = new Date()
  validUntil.setDate(validUntil.getDate() + 8)

  const { data, error } = await supabase.rpc('save_quote', {
    p_quote_id: input.quoteId,
    p_customer_name: input.customer.name.trim(),
    p_customer_email: input.customer.email,
    p_customer_phone: input.customer.phone,
    p_valid_until: getDateOnly(validUntil),
    p_items: input.items.map((item) => ({
      product_id: item.productId || null,
      product_name: item.name,
      description: item.description || '',
      unit_price: item.unitPrice,
      quantity: item.quantity,
    })),
  })

  if (error) throw error

  const savedQuote = Array.isArray(data) ? data[0] : data
  if (!savedQuote) throw new Error('No se pudo guardar la cotización')

  return savedQuote
}

function formatDate(date: Date): string {
  return new Intl.DateTimeFormat('es-CO', {
    day: '2-digit',
    month: 'short',
    year: 'numeric',
  }).format(date)
}

function formatCurrency(value: number): string {
  return new Intl.NumberFormat('es-CO', {
    style: 'currency',
    currency: 'COP',
    minimumFractionDigits: 0,
  }).format(value)
}

async function getLogoDataUrl(logoUrl: string): Promise<string | null> {
  if (!logoUrl) return null
  if (logoUrl.startsWith('data:image/')) return logoUrl

  try {
    const response = await fetch(logoUrl)
    if (!response.ok) return null

    const blob = await response.blob()
    return await new Promise((resolve) => {
      const reader = new FileReader()
      reader.onload = () => resolve(typeof reader.result === 'string' ? reader.result : null)
      reader.onerror = () => resolve(null)
      reader.readAsDataURL(blob)
    })
  } catch {
    // A remote logo is optional; the quote remains usable if it cannot be loaded.
    return null
  }
}

function setFillColor(doc: jsPDF, hex: string): void {
  const [red, green, blue] = hex.match(/[A-Fa-f0-9]{2}/g)!.map((part) => Number.parseInt(part, 16))
  doc.setFillColor(red, green, blue)
}

function setDrawColor(doc: jsPDF, hex: string): void {
  const [red, green, blue] = hex.match(/[A-Fa-f0-9]{2}/g)!.map((part) => Number.parseInt(part, 16))
  doc.setDrawColor(red, green, blue)
}

function setTextColor(doc: jsPDF, hex: string): void {
  const [red, green, blue] = hex.match(/[A-Fa-f0-9]{2}/g)!.map((part) => Number.parseInt(part, 16))
  doc.setTextColor(red, green, blue)
}

export async function generateQuotePDF(
  items: QuoteItem[],
  customer: QuoteCustomer,
  quoteNumber: string,
  validUntilDate: string
): Promise<{ quoteNumber: string; date: string; validUntil: string; total: number; pdf: jsPDF }> {
  const today = new Date()
  const date = formatDate(today)
  const [year, month, day] = validUntilDate.split('-').map(Number)
  const validUntil = formatDate(new Date(year, month - 1, day))
  const total = items.reduce((sum, item) => sum + item.total, 0)
  const store = await getStoreSettings()
  const logoDataUrl = await getLogoDataUrl(store.store_logo)

  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' })
  const tableX = page.margin
  const descriptionEnd = 112
  const quantityEnd = 130
  const unitPriceEnd = 162
  const tableEnd = page.width - page.margin
  const descriptionWidth = descriptionEnd - tableX - 8
  const continuationBodyTop = 42
  let cursorY = 0
  let rowIndex = 0

  const drawTableHeader = (y: number) => {
    setFillColor(doc, colors.technologyBlue)
    doc.roundedRect(tableX, y, tableEnd - tableX, 11, 1.5, 1.5, 'F')
    doc.setFont('helvetica', 'bold')
    doc.setFontSize(8)
    setTextColor(doc, colors.white)
    doc.text('PRODUCTO', tableX + 4, y + 7)
    doc.text('CANT.', (descriptionEnd + quantityEnd) / 2, y + 7, { align: 'center' })
    doc.text('PRECIO UNIT.', unitPriceEnd - 3, y + 7, { align: 'right' })
    doc.text('TOTAL', tableEnd - 4, y + 7, { align: 'right' })
  }

  const drawFooter = () => {
    setDrawColor(doc, colors.border)
    doc.setLineWidth(0.3)
    doc.line(page.margin, page.footerY - 5, tableEnd, page.footerY - 5)
    doc.setFont('helvetica', 'normal')
    doc.setFontSize(8)
    setTextColor(doc, colors.muted)
    doc.text(`${quoteNumber} · Válida hasta ${validUntil}`, page.margin, page.footerY)
  }

  const startContinuationPage = () => {
    doc.addPage()
    setFillColor(doc, colors.nightBlue)
    doc.rect(0, 0, page.width, 25, 'F')
    setFillColor(doc, colors.limeGreen)
    doc.rect(0, 25, page.width, 1.5, 'F')
    doc.setFont('helvetica', 'bold')
    doc.setFontSize(12)
    setTextColor(doc, colors.white)
    doc.text(store.store_name || 'Mi Tienda', page.margin, 12)
    doc.setFont('helvetica', 'normal')
    doc.setFontSize(9)
    doc.text(`Cotización ${quoteNumber} · Continuación`, page.margin, 19)
    drawTableHeader(31)
    cursorY = continuationBodyTop
  }

  // Branded first-page header.
  setFillColor(doc, colors.nightBlue)
  doc.rect(0, 0, page.width, 43, 'F')
  setFillColor(doc, colors.limeGreen)
  doc.rect(0, 42, page.width, 1.5, 'F')

  if (logoDataUrl) {
    try {
      const imageType = logoDataUrl.startsWith('data:image/png') ? 'PNG' : 'JPEG'
      doc.addImage(logoDataUrl, imageType, page.margin, 9, 25, 22, undefined, 'FAST')
    } catch {
      // Keep the text-based store branding if the uploaded logo format is unsupported.
    }
  }

  const storeTextX = logoDataUrl ? page.margin + 31 : page.margin
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(13)
  setTextColor(doc, colors.white)
  doc.text(store.store_name || 'Mi Tienda', storeTextX, 15)
  doc.setFont('helvetica', 'normal')
  doc.setFontSize(8)
  setTextColor(doc, '#DCE8F5')

  const storeDetails = [
    store.store_identification,
    store.store_address,
    [store.store_phone, store.store_email].filter(Boolean).join(' · '),
  ].filter(Boolean)
  storeDetails.slice(0, 3).forEach((detail, index) => {
    const lines = doc.splitTextToSize(detail, 78)
    doc.text(lines.slice(0, 1), storeTextX, 21 + index * 5)
  })

  doc.setFont('helvetica', 'bold')
  doc.setFontSize(18)
  setTextColor(doc, colors.white)
  doc.text('COTIZACIÓN', tableEnd, 13, { align: 'right' })
  doc.setFontSize(10)
  setTextColor(doc, colors.limeGreen)
  doc.text(quoteNumber, tableEnd, 20, { align: 'right' })
  doc.setFont('helvetica', 'normal')
  doc.setFontSize(8)
  setTextColor(doc, colors.white)
  doc.text(`Emitida: ${date}`, tableEnd, 28, { align: 'right' })
  doc.text(`Válida hasta: ${validUntil}`, tableEnd, 34, { align: 'right' })

  // Customer details.
  setFillColor(doc, colors.softGray)
  doc.roundedRect(page.margin, 51, tableEnd - page.margin, 30, 2, 2, 'F')
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(8)
  setTextColor(doc, colors.electricBlue)
  doc.text('COTIZADO PARA', page.margin + 5, 58)
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(11)
  setTextColor(doc, colors.text)
  doc.text(doc.splitTextToSize(customer.name, 105).slice(0, 1), page.margin + 5, 65)
  doc.setFont('helvetica', 'normal')
  doc.setFontSize(8)
  setTextColor(doc, colors.muted)
  const customerDetails = [customer.email, customer.phone].filter(Boolean).join(' · ')
  if (customerDetails) {
    doc.text(doc.splitTextToSize(customerDetails, 160).slice(0, 1), page.margin + 5, 73)
  }

  drawTableHeader(88)
  cursorY = 101

  const startNewPage = () => {
    startContinuationPage()
  }

  items.forEach((item) => {
    const nameLines = doc.splitTextToSize(item.name, descriptionWidth)
    const descriptionLines = item.description
      ? doc.splitTextToSize(item.description, descriptionWidth)
      : []
    const lines = [
      ...nameLines.map((text: string) => ({ text, kind: 'name' as const })),
      ...descriptionLines.map((text: string) => ({ text, kind: 'description' as const })),
    ]
    const rowHeight = 7 + nameLines.length * 4.5 + descriptionLines.length * 3.8
    const freshPageCapacity = page.contentBottom - continuationBodyTop

    if (rowHeight <= freshPageCapacity && cursorY + rowHeight > page.contentBottom) {
      startNewPage()
    }

    let lineIndex = 0
    let firstSegment = true
    while (lineIndex < lines.length) {
      const topPadding = 3
      let segmentHeight = topPadding
      let segmentEnd = lineIndex

      while (segmentEnd < lines.length) {
        const lineHeight = lines[segmentEnd].kind === 'name' ? 4.5 : 3.8
        if (cursorY + segmentHeight + lineHeight + 3 > page.contentBottom) break
        segmentHeight += lineHeight
        segmentEnd += 1
      }

      if (segmentEnd === lineIndex) {
        startNewPage()
        continue
      }

      const bottomPadding = 3
      const actualRowHeight = segmentHeight + bottomPadding
      if (rowIndex % 2 === 0) {
        setFillColor(doc, colors.softGray)
        doc.rect(tableX, cursorY, tableEnd - tableX, actualRowHeight, 'F')
      }

      if (firstSegment) {
        doc.setFont('helvetica', 'normal')
        doc.setFontSize(8)
        setTextColor(doc, colors.text)
        doc.text(String(item.quantity), (descriptionEnd + quantityEnd) / 2, cursorY + 7, { align: 'center' })
        doc.text(formatCurrency(item.unitPrice), unitPriceEnd - 3, cursorY + 7, { align: 'right' })
        doc.setFont('helvetica', 'bold')
        setTextColor(doc, colors.technologyBlue)
        doc.text(formatCurrency(item.total), tableEnd - 4, cursorY + 7, { align: 'right' })
      }

      let lineY = cursorY + topPadding
      for (let index = lineIndex; index < segmentEnd; index += 1) {
        const line = lines[index]
        const isName = line.kind === 'name'
        doc.setFont('helvetica', isName ? 'bold' : 'normal')
        doc.setFontSize(isName ? 8.5 : 7.5)
        setTextColor(doc, isName ? colors.text : colors.muted)
        const lineHeight = isName ? 4.5 : 3.8
        doc.text(line.text, tableX + 4, lineY + lineHeight)
        lineY += lineHeight
      }

      setDrawColor(doc, colors.border)
      doc.setLineWidth(0.2)
      doc.line(tableX, cursorY + actualRowHeight, tableEnd, cursorY + actualRowHeight)
      cursorY += actualRowHeight
      lineIndex = segmentEnd
      firstSegment = false
      rowIndex += 1

      if (lineIndex < lines.length) {
        startNewPage()
        doc.setFont('helvetica', 'italic')
        doc.setFontSize(7)
        setTextColor(doc, colors.muted)
        doc.text('Continuación del detalle del producto', tableX + 4, cursorY + 3)
        cursorY += 5
      }
    }
  })

  const summaryHeight = 24
  const summaryBlockHeight = summaryHeight + 4
  if (cursorY + summaryBlockHeight > page.contentBottom) {
    startNewPage()
  }

  const summaryX = 120
  const summaryWidth = tableEnd - summaryX
  setFillColor(doc, colors.nightBlue)
  doc.roundedRect(summaryX, cursorY + 4, summaryWidth, summaryHeight, 2, 2, 'F')
  setFillColor(doc, colors.limeGreen)
  doc.roundedRect(summaryX, cursorY + 4, 2, summaryHeight, 1, 1, 'F')
  doc.setFont('helvetica', 'normal')
  doc.setFontSize(9)
  setTextColor(doc, colors.white)
  doc.text('TOTAL COTIZADO', summaryX + 7, cursorY + 13)
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(14)
  doc.text(formatCurrency(total), tableEnd - 6, cursorY + 22, { align: 'right' })

  const totalPages = doc.getNumberOfPages()
  for (let pageNumber = 1; pageNumber <= totalPages; pageNumber += 1) {
    doc.setPage(pageNumber)
    drawFooter()
    doc.setFont('helvetica', 'normal')
    doc.setFontSize(8)
    setTextColor(doc, colors.muted)
    doc.text(`Página ${pageNumber} de ${totalPages}`, tableEnd, page.footerY, { align: 'right' })
  }

  return { quoteNumber, date, validUntil, total, pdf: doc }
}

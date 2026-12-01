import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Calendar, FileText, Pencil, Plus } from 'lucide-react'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from '@/components/ui/table'
import { QuoteDialog } from '../components/quote-dialog'
import { getRecentQuotes, type SavedQuote } from '../services/quote-service'

function formatCurrency(value: number): string {
  return new Intl.NumberFormat('es-CO', {
    style: 'currency',
    currency: 'COP',
    minimumFractionDigits: 0,
  }).format(value)
}

function formatDate(value: string): string {
  const dateOnly = /^\d{4}-\d{2}-\d{2}$/.test(value)
  const [year, month, day] = value.split('-').map(Number)
  const date = dateOnly ? new Date(year, month - 1, day) : new Date(value)

  return new Intl.DateTimeFormat('es-CO', {
    day: '2-digit',
    month: 'short',
    year: 'numeric',
  }).format(date)
}

export default function QuotesPage() {
  const [isDialogOpen, setIsDialogOpen] = useState(false)
  const [editingQuote, setEditingQuote] = useState<SavedQuote | null>(null)

  const {
    data: quotes = [],
    isLoading,
    isError,
    refetch,
  } = useQuery({
    queryKey: ['quotes'],
    queryFn: getRecentQuotes,
  })

  const openNewQuote = () => {
    setEditingQuote(null)
    setIsDialogOpen(true)
  }

  const openQuoteForEditing = (quote: SavedQuote) => {
    setEditingQuote(quote)
    setIsDialogOpen(true)
  }

  const handleDialogOpenChange = (open: boolean) => {
    setIsDialogOpen(open)
    if (!open) setEditingQuote(null)
  }

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold tracking-tight">Cotizaciones</h1>
          <p className="text-muted-foreground mt-1">
            Crea, consulta y edita cotizaciones compartidas con tu equipo.
          </p>
        </div>
        <Button onClick={openNewQuote} style={{ backgroundColor: '#0A4174' }}>
          <Plus className="h-4 w-4 mr-2" />
          Nueva Cotización
        </Button>
      </div>

      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2">
            <FileText className="h-5 w-5 text-[#1677FF]" />
            Cotizaciones recientes
          </CardTitle>
          <CardDescription>
            Se muestran las cinco más recientes. Las cotizaciones se comparten entre todos los usuarios.
          </CardDescription>
        </CardHeader>
        <CardContent>
          {isLoading ? (
            <div className="space-y-3">
              {[...Array(3)].map((_, index) => (
                <div key={index} className="h-12 animate-pulse rounded-lg bg-muted/50" />
              ))}
            </div>
          ) : isError ? (
            <div className="flex flex-col items-center gap-3 py-8 text-center">
              <p className="text-sm text-muted-foreground">
                No se pudieron cargar las cotizaciones.
              </p>
              <Button variant="outline" onClick={() => void refetch()}>
                Reintentar
              </Button>
            </div>
          ) : quotes.length === 0 ? (
            <div className="flex flex-col items-center gap-3 py-10 text-center">
              <div className="flex h-12 w-12 items-center justify-center rounded-full bg-[#1677FF]/10">
                <FileText className="h-5 w-5 text-[#1677FF]" />
              </div>
              <div>
                <p className="font-medium">Aún no hay cotizaciones guardadas</p>
                <p className="mt-1 text-sm text-muted-foreground">
                  Crea una cotización y quedará disponible para todo el equipo.
                </p>
              </div>
              <Button onClick={openNewQuote} style={{ backgroundColor: '#0A4174' }}>
                <Plus className="mr-2 h-4 w-4" />
                Crear cotización
              </Button>
            </div>
          ) : (
            <div className="overflow-x-auto">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Número</TableHead>
                    <TableHead>Cliente</TableHead>
                    <TableHead>Actualizada</TableHead>
                    <TableHead>Válida hasta</TableHead>
                    <TableHead className="text-right">Total</TableHead>
                    <TableHead className="text-right">Acción</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {quotes.map((quote) => (
                    <TableRow key={quote.id}>
                      <TableCell>
                        <Badge variant="outline" className="font-mono text-[#0A4174]">
                          {quote.quote_number}
                        </Badge>
                      </TableCell>
                      <TableCell>
                        <div className="font-medium">{quote.customer_name}</div>
                        {quote.customer_email && (
                          <div className="text-xs text-muted-foreground">{quote.customer_email}</div>
                        )}
                      </TableCell>
                      <TableCell className="whitespace-nowrap">
                        <span className="inline-flex items-center gap-2 text-sm text-muted-foreground">
                          <Calendar className="h-4 w-4" />
                          {formatDate(quote.updated_at)}
                        </span>
                      </TableCell>
                      <TableCell className="whitespace-nowrap">
                        {formatDate(quote.valid_until)}
                      </TableCell>
                      <TableCell className="text-right font-semibold">
                        {formatCurrency(Number(quote.total))}
                      </TableCell>
                      <TableCell className="text-right">
                        <Button
                          variant="outline"
                          size="sm"
                          onClick={() => openQuoteForEditing(quote)}
                        >
                          <Pencil className="mr-2 h-4 w-4" />
                          Editar
                        </Button>
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </div>
          )}
        </CardContent>
      </Card>

      <QuoteDialog
        key={editingQuote?.id || 'new-quote'}
        open={isDialogOpen}
        onOpenChange={handleDialogOpenChange}
        initialQuote={editingQuote}
      />
    </div>
  )
}

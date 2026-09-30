import { useQuery } from '@tanstack/react-query'
import { useState } from 'react'
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card'
import { DollarSign, TrendingUp, AlertTriangle, FileSpreadsheet, Receipt, RefreshCw, Calendar } from 'lucide-react'
import { Skeleton } from '@/components/ui/skeleton'
import { Button } from '@/components/ui/button'
import { Badge } from '@/components/ui/badge'
import { inventoryService } from '@/features/inventory/services/inventory-service'
import { salesService } from '@/features/sales/services/sales-service'
import { ReportDialog } from '@/features/reports/components/report-dialog'
import { reinvestmentService } from '@/features/reinvestments/services/reinvestment-service'
import { monthlyClosureService } from '@/features/monthly-closures/services/monthly-closure-service'
import { supabase } from '@/lib/supabase'

interface StatCardProps {
  title: string
  value: string | number
  icon: React.ElementType
  trend?: string
  trendUp?: boolean
  isLoading?: boolean
  accentColor?: string
}

function StatCard({ title, value, icon: Icon, trend, trendUp, isLoading, accentColor = '#0A4174' }: StatCardProps) {
  if (isLoading) {
    return (
      <Card className="backdrop-blur-sm">
        <CardHeader className="flex flex-row items-center justify-between pb-2">
          <Skeleton className="h-4 w-24" />
        </CardHeader>
        <CardContent>
          <Skeleton className="h-8 w-24 mb-2" />
          <Skeleton className="h-3 w-16" />
        </CardContent>
      </Card>
    )
  }

  return (
    <Card className="backdrop-blur-sm border-transparent shadow-sm hover:shadow-md transition-shadow duration-200">
      <CardHeader className="flex flex-row items-center justify-between pb-2">
        <CardTitle className="text-sm font-medium text-muted-foreground">{title}</CardTitle>
        <div
          className="w-9 h-9 rounded-lg flex items-center justify-center"
          style={{ backgroundColor: `${accentColor}15` }}
        >
          <Icon className="h-4 w-4" style={{ color: accentColor }} />
        </div>
      </CardHeader>
      <CardContent>
        <div className="text-2xl font-bold tracking-tight">{value}</div>
        {trend && (
          <div className={`flex items-center text-xs mt-1 ${trendUp ? 'text-green-600' : 'text-red-600'}`}>
            <TrendingUp className={`h-3 w-3 mr-1 ${!trendUp && 'rotate-180'}`} />
            {trend}
          </div>
        )}
      </CardContent>
    </Card>
  )
}

function formatCurrency(value: number): string {
  return new Intl.NumberFormat('es-CO', {
    style: 'currency',
    currency: 'COP',
    minimumFractionDigits: 0,
  }).format(value)
}

function getMonthName(month: number): string {
  const months = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
  ]
  return months[month - 1]
}

export default function DashboardPage() {
  const [isReportDialogOpen, setIsReportDialogOpen] = useState(false)
  const now = new Date()
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  const tomorrow = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1)
  const monthStart = new Date(now.getFullYear(), now.getMonth(), 1)
  const nextMonthStart = new Date(now.getFullYear(), now.getMonth() + 1, 1)

  const { data: products = [], isLoading: isLoadingProducts } = useQuery({
    queryKey: ['products'],
    queryFn: inventoryService.getAllProducts,
  })

  const { data: todaySummary, isLoading: isLoadingTodaySales } = useQuery({
    queryKey: ['sales-summary', 'today', today.toISOString()],
    queryFn: () => salesService.getSalesSummary(today.toISOString(), tomorrow.toISOString()),
    refetchOnMount: 'always',
  })

  const { data: monthSummary, isLoading: isLoadingMonthSales } = useQuery({
    queryKey: ['sales-summary', 'month', monthStart.toISOString()],
    queryFn: () => salesService.getSalesSummary(monthStart.toISOString(), nextMonthStart.toISOString()),
    refetchOnMount: 'always',
  })

  const { data: allTimeSummary, isLoading: isLoadingAllSales } = useQuery({
    queryKey: ['sales-summary', 'all'],
    queryFn: () => salesService.getSalesSummary(),
    refetchOnMount: 'always',
  })

  const { data: expenses = [], isLoading: isLoadingExpenses } = useQuery({
    queryKey: ['expenses'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('expenses')
        .select('*')
        .order('created_at', { ascending: false })
      if (error) throw error
      return data || []
    },
  })

  const { data: availableBalance = 0, isLoading: isLoadingAvailableBalance } = useQuery({
    queryKey: ['available-balance'],
    queryFn: reinvestmentService.getAvailableBalance,
  })

  const { data: closures = [] } = useQuery({
    queryKey: ['monthly-closures'],
    queryFn: monthlyClosureService.getClosures,
  })

  const todayTotal = todaySummary?.total_sales || 0
  const monthTotal = monthSummary?.total_sales || 0
  const monthlyProfit = monthSummary?.estimated_profit || 0

  const profitMargin = monthTotal > 0 ? ((monthlyProfit / monthTotal) * 100).toFixed(1) : '0'
  const totalSalesAmount = allTimeSummary?.total_sales || 0

  const totalExpenses = expenses.reduce((acc, e) => acc + Number(e.amount), 0)

  const lowStockProducts = products.filter((p) => p.stock <= p.min_stock)

  return (
    <div className="space-y-8">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-3xl font-bold tracking-tight">Dashboard</h1>
          <p className="text-muted-foreground mt-1">
            Resumen de actividad de tu negocio
          </p>
        </div>
        <Button onClick={() => setIsReportDialogOpen(true)} variant="outline">
          <FileSpreadsheet className="h-4 w-4 mr-2" />
          Reportes
        </Button>
      </div>

      <div className="grid gap-5 md:grid-cols-2 lg:grid-cols-4">
        <StatCard
          title="Ventas del día"
          value={formatCurrency(todayTotal)}
          icon={DollarSign}
          trend={todaySummary?.sales_count ? `${todaySummary.sales_count} ventas` : undefined}
          isLoading={isLoadingTodaySales}
          accentColor="#0A4174"
        />
        <StatCard
          title="Ventas del mes"
          value={formatCurrency(monthTotal)}
          icon={TrendingUp}
          trend={`${monthSummary?.sales_count || 0} ventas`}
          trendUp
          isLoading={isLoadingMonthSales}
          accentColor="#49769F"
        />
        <StatCard
          title="Utilidad estimada"
          value={formatCurrency(monthlyProfit)}
          icon={TrendingUp}
          trend={`Margen ${profitMargin}%`}
          trendUp
          isLoading={isLoadingMonthSales}
          accentColor="#7BBDE8"
        />
      </div>

      <div className="grid gap-5 md:grid-cols-2 lg:grid-cols-4">
        <StatCard
          title="Ventas totales"
          value={formatCurrency(totalSalesAmount)}
          icon={DollarSign}
          trend={`${allTimeSummary?.sales_count || 0} ventas`}
          isLoading={isLoadingAllSales}
          accentColor="#0D7C3E"
        />
        <StatCard
          title="Saldo disponible"
          value={formatCurrency(availableBalance)}
          icon={RefreshCw}
          trend="Después de reinversiones"
          isLoading={isLoadingAvailableBalance}
          accentColor="#059669"
        />
        <StatCard
          title="Gastos totales"
          value={formatCurrency(totalExpenses)}
          icon={Receipt}
          trend={`${expenses.length} gastos`}
          isLoading={isLoadingExpenses}
          accentColor="#C73E3E"
        />
      </div>

      <div className="grid gap-5 md:grid-cols-3">
        <Card className="backdrop-blur-sm border-transparent shadow-sm">
          <CardHeader className="pb-3">
            <CardTitle className="flex items-center gap-2 text-base">
              <div className="w-7 h-7 rounded-lg flex items-center justify-center bg-yellow-500/10">
                <AlertTriangle className="h-4 w-4 text-yellow-600" />
              </div>
              Stock bajo
            </CardTitle>
          </CardHeader>
          <CardContent>
            {isLoadingProducts ? (
              <div className="space-y-3">
                {[...Array(4)].map((_, i) => (
                  <Skeleton key={i} className="h-4 w-full" />
                ))}
              </div>
            ) : lowStockProducts.length === 0 ? (
              <div className="flex flex-col items-center justify-center py-6 text-center">
                <div className="w-12 h-12 rounded-full bg-green-500/10 flex items-center justify-center mb-3">
                  <svg className="w-6 h-6 text-green-600" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                    <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M5 13l4 4L19 7" />
                  </svg>
                </div>
                <p className="text-sm text-muted-foreground">Todo bien con el inventario</p>
              </div>
            ) : (
              <div className="space-y-2">
                {lowStockProducts.slice(0, 5).map((product) => (
                  <div
                    key={product.id}
                    className="flex items-center justify-between p-2 rounded-lg hover:bg-muted/50 transition-colors"
                  >
                    <span className="text-sm font-medium">{product.name}</span>
                    <span className="text-sm font-semibold text-yellow-600">{product.stock} und</span>
                  </div>
                ))}
              </div>
            )}
          </CardContent>
        </Card>
      </div>

      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2">
            <Calendar className="h-5 w-5" />
            Resumen de Meses
          </CardTitle>
        </CardHeader>
        <CardContent>
          <div className="space-y-3">
            <div className="flex items-center justify-between p-3 rounded-lg border bg-green-50 dark:bg-green-950/20 border-green-200 dark:border-green-900">
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-full bg-green-100 dark:bg-green-900 flex items-center justify-center">
                  <span className="text-sm font-bold text-green-700 dark:text-green-400">
                    {today.toLocaleDateString('es-CO', { month: 'short' }).charAt(0).toUpperCase()}
                  </span>
                </div>
                <div>
                  <p className="font-medium">
                    {today.toLocaleDateString('es-CO', { month: 'long', year: 'numeric' }).charAt(0).toUpperCase() + 
                     today.toLocaleDateString('es-CO', { month: 'long', year: 'numeric' }).slice(1)}
                  </p>
                  <Badge variant="secondary" className="bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-400 mt-1">
                    Mes actual - Abierto
                  </Badge>
                </div>
              </div>
              <div className="text-right">
                <p className="text-lg font-bold text-green-600">{formatCurrency(monthTotal)}</p>
                <p className="text-xs text-muted-foreground">{monthSummary?.sales_count || 0} ventas</p>
              </div>
            </div>

            {closures.slice(0, 6).map((closure) => (
              <div
                key={closure.id}
                className="flex items-center justify-between p-3 rounded-lg border bg-muted/50"
              >
                <div className="flex items-center gap-3">
                  <div className="w-10 h-10 rounded-full bg-muted flex items-center justify-center">
                    <span className="text-sm font-bold text-muted-foreground">
                      {getMonthName(closure.month).charAt(0).toUpperCase()}
                    </span>
                  </div>
                  <div>
                    <p className="font-medium">
                      {getMonthName(closure.month)} {closure.year}
                    </p>
                    <Badge variant="outline" className="mt-1">
                      Cerrado
                    </Badge>
                  </div>
                </div>
                <div className="text-right">
                  <p className="text-lg font-bold">{formatCurrency(Number(closure.total_sales))}</p>
                  <p className="text-xs text-muted-foreground">
                    Balance: {formatCurrency(Number(closure.closing_balance))}
                  </p>
                </div>
              </div>
            ))}

            {closures.length === 0 && (
              <p className="text-center text-muted-foreground py-4">
                No hay meses cerrados aún
              </p>
            )}
          </div>
        </CardContent>
      </Card>

      <ReportDialog
        open={isReportDialogOpen}
        onOpenChange={setIsReportDialogOpen}
      />
    </div>
  )
}

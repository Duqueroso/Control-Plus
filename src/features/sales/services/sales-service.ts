import { supabase } from '@/lib/supabase'
import type { Sale } from '@/types'

export interface SalesSummary {
  sales_count: number
  total_sales: number
  units_sold: number
  estimated_profit: number
  cancelled_count: number
  cancelled_amount: number
}

export interface MonthlySalesSummary {
  month: number
  sales_count: number
  total_sales: number
}

export const salesService = {
  async getSales(): Promise<Sale[]> {
    const { data, error } = await supabase
      .from('sales')
      .select('*, sale_items(*, products(name, purchase_price))')
      .order('created_at', { ascending: false })

    if (error) throw error
    return data || []
  },

  async getAllSales(): Promise<Sale[]> {
    const pageSize = 250
    const sales: Sale[] = []
    let offset = 0
    let totalCount = 0

    do {
      const { data, error, count } = await supabase
        .from('sales')
        .select('*, sale_items(*, products(name, purchase_price))', { count: 'exact' })
        .order('created_at', { ascending: false })
        .order('id', { ascending: false })
        .range(offset, offset + pageSize - 1)

      if (error) throw error

      const page = (data || []) as Sale[]
      if (offset === 0) totalCount = count ?? page.length
      if (page.length === 0 && offset < totalCount) {
        throw new Error('No se pudieron cargar todas las ventas del historial')
      }

      sales.push(...page)
      offset += page.length
    } while (offset < totalCount)

    return sales
  },

  async getSalesSummary(startAt: string | null = null, endAt: string | null = null): Promise<SalesSummary> {
    const { data, error } = await supabase.rpc('get_sales_summary', {
      p_start_at: startAt,
      p_end_at: endAt,
    })

    if (error) throw error

    const summary = Array.isArray(data) ? data[0] : data
    return {
      sales_count: Number(summary?.sales_count) || 0,
      total_sales: Number(summary?.total_sales) || 0,
      units_sold: Number(summary?.units_sold) || 0,
      estimated_profit: Number(summary?.estimated_profit) || 0,
      cancelled_count: Number(summary?.cancelled_count) || 0,
      cancelled_amount: Number(summary?.cancelled_amount) || 0,
    }
  },

  async getMonthlySalesSummary(year: number): Promise<MonthlySalesSummary[]> {
    const { data, error } = await supabase.rpc('get_monthly_sales_summary', {
      p_year: year,
    })

    if (error) throw error
    return (data || []).map((row: MonthlySalesSummary) => ({
      month: Number(row.month),
      sales_count: Number(row.sales_count) || 0,
      total_sales: Number(row.total_sales) || 0,
    }))
  },

  async getSale(id: string): Promise<Sale | null> {
    const { data, error } = await supabase
      .from('sales')
      .select('*, sale_items(*, products(name, purchase_price))')
      .eq('id', id)
      .single()

    if (error) throw error
    return data
  },

  async createSale(sale: {
    userId: string
    total: number
    subtotal: number
    discountPercent: number | null
    discountAmount: number | null
    paymentMethod: 'cash' | 'transfer' | 'qr' | 'card'
    items: {
      productId: string
      quantity: number
      unitPrice: number
      total: number
    }[]
  }): Promise<Sale> {
    const { data: saleData, error: saleError } = await supabase
      .from('sales')
      .insert({
        user_id: sale.userId,
        subtotal: sale.subtotal,
        total: sale.total,
        discount_percent: sale.discountPercent,
        discount_amount: sale.discountAmount,
        payment_method: sale.paymentMethod,
        status: 'completed',
      })
      .select()
      .single()

    if (saleError) throw saleError

    const saleItems = sale.items.map((item) => ({
      sale_id: saleData.id,
      product_id: item.productId,
      quantity: item.quantity,
      unit_price: item.unitPrice,
      total: item.total,
    }))

    const { error: itemsError } = await supabase
      .from('sale_items')
      .insert(saleItems)

    if (itemsError) throw itemsError

    for (const item of sale.items) {
      const { data: product } = await supabase
        .from('products')
        .select('inventory_tracked')
        .eq('id', item.productId)
        .single()

      if (product?.inventory_tracked !== false) {
        const { error: updateError } = await supabase.rpc('decrement_stock', {
          product_id: item.productId,
          quantity: item.quantity,
        })

        if (updateError) {
          throw new Error(`Error decrementando stock: ${updateError.message}`)
        }
      }
    }

    return {
      ...saleData,
      items: saleItems,
    } as Sale & { items: typeof saleItems }
  },

  async getTodaySales(): Promise<Sale[]> {
    const today = new Date()
    today.setHours(0, 0, 0, 0)

    const { data, error } = await supabase
      .from('sales')
      .select('*, sale_items(*)')
      .eq('status', 'completed')
      .gte('created_at', today.toISOString())
      .order('created_at', { ascending: false })

    if (error) throw error
    return data || []
  },

  async getSalesByDateRange(startDate: Date, endDate: Date): Promise<Sale[]> {
    const { data, error } = await supabase
      .from('sales')
      .select('*, sale_items(*)')
      .eq('status', 'completed')
      .gte('created_at', startDate.toISOString())
      .lte('created_at', endDate.toISOString())
      .order('created_at', { ascending: false })

    if (error) throw error
    return data || []
  },

  async getSalesByMonth(month: number, year: number): Promise<Sale[]> {
    const startDate = new Date(year, month - 1, 1)
    const endDate = new Date(year, month, 0, 23, 59, 59)
    return this.getSalesByDateRange(startDate, endDate)
  },

  async cancelSale(saleId: string, items: { product_id: string; quantity: number }[]): Promise<void> {
    for (const item of items) {
      const { data: product } = await supabase
        .from('products')
        .select('inventory_tracked')
        .eq('id', item.product_id)
        .single()

      if (product?.inventory_tracked !== false) {
        const { error: rpcError } = await supabase.rpc('increment_stock', {
          product_id: item.product_id,
          quantity: item.quantity,
        })
        if (rpcError) throw new Error(`Error revertiendo stock: ${rpcError.message}`)
      }
    }

    const { error } = await supabase
      .from('sales')
      .update({ status: 'cancelled' })
      .eq('id', saleId)

    if (error) throw error
  },
}

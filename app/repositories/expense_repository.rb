module Repositories
  class ExpenseRepository
    def initialize(user)
      @user = user
      @relation = user.expenses.includes(:category)
    end
    
    def find_by_month(year, month)
      @relation
        .where('EXTRACT(YEAR FROM expense_date) = ?', year)
        .where('EXTRACT(MONTH FROM expense_date) = ?', month)
        .order(expense_date: :desc)
    end
    
    def find_by_date_range(start_date, end_date)
      @relation
        .where(expense_date: start_date..end_date)
        .order(expense_date: :desc)
    end
    
    def total_by_category(start_date, end_date)
      @relation
        .where(expense_date: start_date..end_date)
        .group(:category_id)
        .sum(:amount)
    end
    
    def monthly_totals(year)
      @relation
        .where('EXTRACT(YEAR FROM expense_date) = ?', year)
        .group("EXTRACT(MONTH FROM expense_date)")
        .sum(:amount)
    end
    
    def recent(limit = 10)
      @relation.order(expense_date: :desc, created_at: :desc).limit(limit)
    end
    
    def search(query)
      @relation.where('description ILIKE ?', "%#{query}%")
    end
    
    def by_category(category_id)
      @relation.where(category_id: category_id)
    end
  end
end

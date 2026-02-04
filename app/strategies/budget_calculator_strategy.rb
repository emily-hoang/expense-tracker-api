module Strategies
  class BudgetCalculatorStrategy
    def self.for(budget)
      case budget.period_type
      when 'monthly'
        MonthlyBudgetCalculator.new(budget)
      when 'annual'
        AnnualBudgetCalculator.new(budget)
      else
        raise ArgumentError, "Unknown period type: #{budget.period_type}"
      end
    end
  end
  
  class MonthlyBudgetCalculator
    def initialize(budget)
      @budget = budget
    end
    
    def spent_amount(date = Date.today)
      year = date.year
      month = date.month
      
      Expense.where(
        user_id: @budget.user_id,
        category_id: @budget.category_id,
        expense_date: Date.new(year, month, 1)..Date.new(year, month, -1)
      ).sum(:amount)
    end
    
    def remaining_amount(date = Date.today)
      @budget.amount - spent_amount(date)
    end
    
    def percentage_used(date = Date.today)
      return 0 if @budget.amount.zero?
      (spent_amount(date) / @budget.amount * 100).round(2)
    end
    
    def days_remaining(date = Date.today)
      date.end_of_month.day - date.day + 1
    end
    
    def daily_budget_remaining(date = Date.today)
      remaining = remaining_amount(date)
      days = days_remaining(date)
      return 0 if days.zero?
      (remaining / days).round(2)
    end
  end
  
  class AnnualBudgetCalculator
    def initialize(budget)
      @budget = budget
    end
    
    def spent_amount(date = Date.today)
      year = date.year
      
      Expense.where(
        user_id: @budget.user_id,
        category_id: @budget.category_id,
        expense_date: Date.new(year, 1, 1)..Date.new(year, 12, -1)
      ).sum(:amount)
    end
    
    def remaining_amount(date = Date.today)
      @budget.amount - spent_amount(date)
    end
    
    def percentage_used(date = Date.today)
      return 0 if @budget.amount.zero?
      (spent_amount(date) / @budget.amount * 100).round(2)
    end
    
    def months_remaining(date = Date.today)
      12 - date.month + 1
    end
    
    def monthly_budget_remaining(date = Date.today)
      remaining = remaining_amount(date)
      months = months_remaining(date)
      return 0 if months.zero?
      (remaining / months).round(2)
    end
  end
end

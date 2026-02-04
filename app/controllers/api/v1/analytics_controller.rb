module Api
  module V1
    class AnalyticsController < ApplicationController
      before_action :authenticate_user!
      
      def monthly_comparison
        current_month = parse_date(params[:current_month]) || Date.today
        previous_month = parse_date(params[:previous_month]) || 1.month.ago
        
        result = Services::MonthlyComparisonService.new(
          current_user,
          current_month: current_month,
          previous_month: previous_month
        ).call
        
        render json: result
      end
      
      def category_breakdown
        start_date = parse_date(params[:start_date]) || Date.today.beginning_of_month
        end_date = parse_date(params[:end_date]) || Date.today.end_of_month
        
        repository = Repositories::ExpenseRepository.new(current_user)
        totals = repository.total_by_category(start_date, end_date)
        
        result = totals.map do |category_id, amount|
          category = Category.find_by(id: category_id)
          {
            category_id: category_id,
            category_name: category&.name || 'Uncategorized',
            amount: amount,
            color: category&.color
          }
        end
        
        render json: { breakdown: result, total: result.sum { |c| c[:amount] } }
      end
      
      private
      
      def parse_date(date_string)
        return nil unless date_string
        Date.parse(date_string)
      rescue ArgumentError
        nil
      end
    end
  end
end

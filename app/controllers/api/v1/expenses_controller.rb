module Api
  module V1
    class ExpensesController < ApplicationController
      before_action :authenticate_user!
      before_action :set_expense, only: [:show, :update, :destroy]
      
      def index
        repository = Repositories::ExpenseRepository.new(current_user)
        
        @expenses = if params[:month] && params[:year]
          repository.find_by_month(params[:year].to_i, params[:month].to_i)
        else
          repository.recent(50)
        end
        
        render json: ExpenseSerializer.new(@expenses).serializable_hash
      end
      
      def show
        render json: ExpenseSerializer.new(@expense).serializable_hash
      end
      
      def create
        result = Services::ExpenseCreationService.new(
          current_user,
          expense_params
        ).call
        
        if result.success?
          render json: ExpenseSerializer.new(result.expense).serializable_hash,
                 status: :created
        else
          render json: { errors: result.errors }, status: :unprocessable_entity
        end
      end
      
      def update
        if @expense.update(expense_params)
          render json: ExpenseSerializer.new(@expense).serializable_hash
        else
          render json: { errors: @expense.errors.full_messages },
                 status: :unprocessable_entity
        end
      end
      
      def destroy
        @expense.destroy
        head :no_content
      end
      
      private
      
      def set_expense
        @expense = current_user.expenses.find(params[:id])
      end
      
      def expense_params
        params.require(:expense).permit(
          :amount,
          :description,
          :expense_date,
          :category_id,
          :payment_method,
          :notes
        )
      end
    end
  end
end

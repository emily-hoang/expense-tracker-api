module Api
  module V1
    class ImportsController < ApplicationController
      before_action :authenticate_user!
      before_action :set_import_record, only: [:show, :destroy]
      
      def index
        @imports = current_user.import_records
                              .recent
                              .page(params[:page])
                              .per(20)
        
        render json: {
          imports: @imports.map { |i| serialize_import(i) },
          pagination: pagination_meta(@imports)
        }
      end
      
      def show
        render json: {
          import: serialize_import(@import_record),
          expenses: @import_record.expenses.includes(:category).limit(100).map { |e| 
            ExpenseSerializer.new(e).serializable_hash 
          }
        }
      end
      
      def create
        # Validate file
        unless params[:file].present?
          return render json: { error: 'No file provided' }, status: :unprocessable_entity
        end
        
        file = params[:file]
        
        unless file.content_type.in?(['text/csv', 'application/csv', 'text/plain'])
          return render json: { error: 'Invalid file type. Please upload a CSV file.' }, 
                       status: :unprocessable_entity
        end
        
        # Save file temporarily
        file_path = save_uploaded_file(file)
        
        # Process in background
        options = {
          import_income: params[:import_income] == 'true'
        }
        
        CsvImportJob.perform_later(current_user.id, file_path, options)
        
        render json: { 
          message: 'Import started. You will be notified when complete.',
          status: 'processing'
        }, status: :accepted
      end
      
      def preview
        unless params[:file].present?
          return render json: { error: 'No file provided' }, status: :unprocessable_entity
        end
        
        file = params[:file]
        file_path = save_uploaded_file(file)
        
        # Parse first 10 rows for preview
        parser = Services::CsvParserService.new(file_path)
        result = parser.parse
        
        # Clean up
        File.delete(file_path) if File.exist?(file_path)
        
        if result[:success]
          categorizer = Services::TransactionCategorizer.new(current_user)
          
          preview_rows = result[:rows].first(10).map do |row|
            category = categorizer.categorize(row[:merchant], row[:description])
            
            row.merge(
              suggested_category: category ? {
                id: category.id,
                name: category.name
              } : nil
            )
          end
          
          render json: {
            preview: preview_rows,
            total_rows: result[:total_count],
            errors: result[:errors]
          }
        else
          render json: { errors: result[:errors] }, status: :unprocessable_entity
        end
      end
      
      def destroy
        if @import_record.in_progress?
          return render json: { error: 'Cannot delete import in progress' }, 
                       status: :unprocessable_entity
        end
        
        @import_record.destroy
        head :no_content
      end
      
      private
      
      def set_import_record
        @import_record = current_user.import_records.find(params[:id])
      end
      
      def save_uploaded_file(file)
        dir = Rails.root.join('tmp', 'imports', current_user.id.to_s)
        FileUtils.mkdir_p(dir)
        
        filename = "#{SecureRandom.uuid}_#{file.original_filename}"
        file_path = dir.join(filename)
        
        File.open(file_path, 'wb') do |f|
          f.write(file.read)
        end
        
        file_path.to_s
      end
      
      def serialize_import(import)
        {
          id: import.id,
          filename: import.filename,
          status: import.status,
          total_rows: import.total_rows,
          imported_count: import.imported_count,
          skipped_count: import.skipped_count,
          failed_count: import.failed_count,
          success_rate: import.success_rate,
          error_messages: import.error_messages,
          import_summary: import.import_summary,
          started_at: import.started_at,
          completed_at: import.completed_at,
          created_at: import.created_at
        }
      end
      
      def pagination_meta(collection)
        {
          current_page: collection.current_page,
          total_pages: collection.total_pages,
          total_count: collection.total_count,
          per_page: collection.limit_value
        }
      end
    end
  end
end

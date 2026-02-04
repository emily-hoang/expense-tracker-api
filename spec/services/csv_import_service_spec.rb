# spec/services/csv_import_service_spec.rb
RSpec.describe Services::CsvImportService do
  let(:user) { create(:user) }
  let(:csv_content) do
    <<~CSV
      Effective Date,Entered Date,Transaction Description,Amount,Balance
      ,04/02/2026,"VISA-COLES 0657 GREENSBOROUGH","-$50.00","$100.00"
      ,04/02/2026,"Transfer from Savings","$100.00","$150.00"
    CSV
  end
  
  let(:file_path) do
    file = Tempfile.new(['test', '.csv'])
    file.write(csv_content)
    file.close
    file.path
  end
  
  subject { described_class.new(user, file_path) }
  
  describe '#call' do
    it 'creates import record' do
      expect { subject.call }.to change(ImportRecord, :count).by(1)
    end
    
    it 'imports expenses correctly' do
      expect { subject.call }.to change(user.expenses, :count).by(1)
    end
    
    it 'skips income by default' do
      result = subject.call
      expect(result.import_record.skipped_count).to eq(1)
    end
    
    it 'extracts merchant names' do
      subject.call
      expense = user.expenses.last
      expect(expense.merchant_name).to eq('Coles 0657')
    end
  end
end

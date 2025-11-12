require 'net/http'
require 'uri'
require 'json'

class MessagesController < ApplicationController
  def create
    @chat_thread = ChatThread.find(params[:chat_thread_id])
    @message = @chat_thread.messages.build(message_params)

    context = @chat_thread.context || ""
    full_prompt = context + "\n" + @message.prompt

    response = openai_api_call(full_prompt)
    
    begin
      response = openai_api_call(@message.prompt)
      
      # HTTPステータスコードが200番台（成功）かチェック
      if response.is_a?(Net::HTTPSuccess)
        response_body = JSON.parse(response.body)
        @message.response = response_body['choices'][0]['message']['content']

      if @chat_thread.messages.count == 0
        generated_title = generate_title(@message.prompt)
        @chat_thread.update(title: generated_title)
      end
        
        if @message.save
          new_context = context + "\n" + @message.prompt + "\n" + @message.response
          @chat_thread.update(context: new_context.last(1500))
          render json: {
          response: @message.response,
          thread_title: @chat_thread.title
        }
        else
          render json: { error: @message.errors.full_messages.join(', ') }, status: :unprocessable_entity
        end
      else
        render json: { error: "APIリクエストが失敗しました (ステータス: #{response.code})" }, status: :unprocessable_entity
      end
    rescue JSON::ParserError => e
      render json: { error: 'レスポンスの解析に失敗しました' }, status: :unprocessable_entity
    rescue StandardError => e
      Rails.logger.error("OpenAI API Error: #{e.message}")
      render json: { error: 'APIリクエスト中にエラーが発生しました' }, status: :internal_server_error
    end
  end

  private

  def message_params
    params.require(:message).permit(:prompt)
  end

  def openai_api_call(prompt)
    uri = URI('https://api.openai.com/v1/chat/completions')
    
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    
    if Rails.env.development?
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE
    end
    
    request = Net::HTTP::Post.new(uri.path)
    request['Content-Type'] = 'application/json'
    request['Authorization'] = "Bearer #{ENV['OPENAI_API_KEY']}"
    
    request.body = {
      model: "gpt-4o",
      messages: [{ role: "user", content: prompt }]
    }.to_json
    
    http.request(request)  # Net::HTTPResponseオブジェクトを返す
  end

  def generate_title(content)
  title_prompt = "以下の会話の開始プロンプトから、この会話スレッドの内容を予測し、5単語以内の簡潔なタイトルを生成してください。タイトルは今後の会話も含めてスレッドの内容を想像できるものにしてください。\n\nプロンプト: #{content}\n\nタイトル:"

  response = openai_api_call(title_prompt)
  if response.is_a?(Net::HTTPSuccess)  # ←ここを修正
    response_body = JSON.parse(response.body)
    generated_title = response_body['choices'][0]['message']['content'].strip
    return generated_title
  else
    return "新しい会話スレッド"
  end
  rescue StandardError => e
  Rails.logger.error("Title generation error: #{e.message}")
  return "新しい会話スレッド"
  end
end

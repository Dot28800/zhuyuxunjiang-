import openai

client = openai.OpenAI(
  api_key="sk-h4F7Ut5sKoESzj7vB89d8f72FcA442EcA7Ac476c02136007",  # Replace with your AIHubMix generated key
  base_url="https://aihubmix.com/v1"
)

response = client.chat.completions.create(
  model="kimi-for-coding-free",
  messages=[
      {"role": "user", "content": "Hello, how are you?"}
  ]
)

print(response.choices[0].message.content)
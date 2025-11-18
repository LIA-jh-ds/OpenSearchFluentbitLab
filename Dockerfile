FROM python:3.9.25-alpine3.22
WORKDIR /app
COPY app.py .
EXPOSE 8000
COPY . . 
RUN python3 -m pip install Django

CMD ["django-admin", "runserver", "0.0.0.0:8000","--pythonpath=.", "--settings=app"]
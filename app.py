from django.urls import re_path
from django.http import HttpResponse

DEBUG = True
SECRET_KEY = '1234'
ROOT_URLCONF = __name__

def home(request):
    return HttpResponse("minimal app")

urlpatterns = [
    re_path(r'^$', home, name='homepage'),
]

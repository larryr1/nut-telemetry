#!/bin/python3

# Pull UPS data from NUT via TCP and send the information to a report server
# Larry Rowe on 2/12/2026

from os import getenv
import socket
import time
import requests
from dotenv import load_dotenv

load_dotenv()

tcp_byte_limit = int(getenv('TCP_BYTE_LIMIT', 8096))
nut_host = getenv('NUT_HOST', 'localhost')
nut_port = int(getenv('NUT_PORT', 3493))

def get_ups_list(nut_host, nut_port):
  """Retrieve the list of UPS devices from the NUT server."""
  with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.connect((nut_host, nut_port))
    s.sendall(b'LIST UPS\n')
    data = s.recv(tcp_byte_limit)
  ups_list = data.decode('utf-8').strip().splitlines()[1:-1]  # Skip the first and last lines which are headers and footers
  # return ups name and description
  return [(line.split()[0], line.split()[1]) for line in ups_list] # this is inefficient but i don't care

def get_ups_variables(nut_host, nut_port, ups_name):
  """Retrieve the variables for a specific UPS device from the NUT server."""
  with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.connect((nut_host, nut_port))
    s.sendall(f'LIST VAR {ups_name}\n'.encode('utf-8'))
    data = s.recv(tcp_byte_limit)
  variables = data.decode('utf-8').strip().splitlines()[1:-1]  # Skip the first and last lines which are headers and footers
  return {line.split()[1]: line.split()[2] for line in variables}  # return a dictionary of variable name and value

def do_report(nut_host, nut_port):
  """Collect UPS data and prepare the report body."""
  ups_list = get_ups_list(nut_host, nut_port)
  report_body = []
  for ups_name, ups_description in ups_list:
    variables = get_ups_variables(nut_host, nut_port, ups_name)
    report_body.append({
      'name': ups_name,
      'description': ups_description,
      'variables': variables
    })
  return report_body

report_server_url = getenv('REPORT_SERVER_TELEMETRY_URL')

while True:
  try:
    report_body = do_report(nut_host, nut_port)
    response = requests.post(report_server_url, json=report_body)
    if response.status_code == 200:
      print("Report sent successfully.")
    else:
      print(f"Failed to send report. Status code: {response.status_code}, Response: {response.text}")
  except Exception as e:
    print(f"An error occurred: {e}")
    
  time.sleep(int(getenv('WAIT_TIME', 15)))
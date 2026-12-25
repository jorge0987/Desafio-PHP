<?php

// Erros vão para o log do contêiner, nunca para a resposta.
error_reporting(E_ALL);
ini_set('display_errors', '0');
ini_set('log_errors', '1');
ini_set('error_log', 'php://stderr');

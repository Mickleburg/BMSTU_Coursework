package main

import (
	"encoding/csv"
	"flag"
	"fmt"
	"math/big"
	"os"
	"runtime"
	"strconv"
	"sync"
	"time"
)

// Фиксированный пул: работники получают функции-задачи из общего канала.
func pool(workers int, tasks []func()) {
	jobs := make(chan func())
	var done sync.WaitGroup
	for i := 0; i < workers; i++ {
		done.Add(1)
		go func() {
			defer done.Done()
			for job := range jobs {
				// Получение функции из канала ещё не выполняет её — нужен вызов.
				job()
			}
		}()
	}
	for _, task := range tasks {
		jobs <- task
	}
	// После закрытия канала работники закончат оставшиеся задачи и выйдут из range.
	close(jobs)
	done.Wait()
}

func basePrimes(n int) []int {
	marked := make([]bool, n+1)
	var result []int
	for p := 2; p <= n; p++ {
		if !marked[p] {
			result = append(result, p)
			// Кратные меньше p*p уже вычеркнуты меньшими простыми.
			for k := p * p; k <= n; k += p {
				marked[k] = true
			}
		}
	}
	return result
}

func sieveSegment(start, end int, primes []int) int {
	// У сегмента собственный массив, поэтому работники не конфликтуют при записи.
	marked := make([]bool, end-start)
	for _, p := range primes {
		// Округляем start вверх до кратного p, но не начинаем раньше p*p.
		first := max(p*p, ((start+p-1)/p)*p)
		for k := first; k < end; k += p {
			marked[k-start] = true
		}
	}
	for k := end - 1; k >= start; k-- {
		// Первое невычеркнутое число при обходе справа — максимум этого сегмента.
		if !marked[k-start] {
			return k
		}
	}
	return 0 // В пустом сегменте или сегменте без простых кандидата нет.
}

func largestPrime(n, workers int) int {
	root := 0
	for (root+1)*(root+1) <= n {
		root++
	}
	primes := basePrimes(root)
	// Для всех сегментов достаточно простых до целой части sqrt(n).
	if workers == 0 {
		return sieveSegment(2, n+1, primes)
	}
	answers := make([]int, workers)
	tasks := make([]func(), workers)
	for i := range tasks {
		tasks[i] = func() {
			// Делим [2, n+1) на непересекающиеся полуинтервалы.
			answers[i] = sieveSegment(2+(n-1)*i/workers, 2+(n-1)*(i+1)/workers, primes)
		}
	}
	pool(workers, tasks)
	// Работники завершились; главный поток выбирает максимум их ответов.
	answer := 0
	for _, value := range answers {
		answer = max(answer, value)
	}
	return answer
}

func product(start, end int) *big.Int {
	// Пустое произведение равно 1. Правая граница отрезка не включается.
	result, factor := big.NewInt(1), new(big.Int)
	for i := start; i < end; i++ {
		// big.Int хранит точное целое; методы меняют объект-получатель.
		result.Mul(result, factor.SetInt64(int64(i)))
	}
	return result
}

func factorial(n, workers int) *big.Int {
	if workers == 0 {
		return product(1, n+1)
	}
	parts := make([]*big.Int, workers)
	tasks := make([]func(), workers)
	for i := range tasks {
		// Сохраняем задачу, которая посчитает только свой участок множителей.
		tasks[i] = func() { parts[i] = product(1+n*i/workers, 1+n*(i+1)/workers) }
	}
	pool(workers, tasks)
	result := big.NewInt(1)
	for _, part := range parts {
		// Сборку выполняет главный поток после завершения всех частичных произведений.
		result.Mul(result, part)
	}
	return result
}

// Возвращает пару F(n), F(n+1) обычным циклом сложений.
func fibPair(n int) (*big.Int, *big.Int) {
	a, b := big.NewInt(0), big.NewInt(1)
	for i := 0; i < n; i++ {
		// Старые a и b нужны до конца сложения, поэтому результат создаём отдельно.
		next := new(big.Int).Add(a, b)
		a, b = b, next
	}
	return a, b
}

func fibonacci(n, workers int) *big.Int {
	if workers == 0 {
		a, _ := fibPair(n)
		return a
	}
	parts := make([][2]*big.Int, workers)
	tasks := make([]func(), workers)
	for i := range tasks {
		tasks[i] = func() {
			// Делим индекс n на длины блоков, а не само значение F(n).
			parts[i][0], parts[i][1] = fibPair(n*(i+1)/workers - n*i/workers)
		}
	}
	pool(workers, tasks)
	a, b := big.NewInt(0), big.NewInt(1)
	for _, part := range parts {
		c, d := part[0], part[1]
		// (a,b) — пара для накопленного индекса, (c,d) — для очередного блока.
		// F(k+m)=a*d+(b-a)*c; F(k+m+1)=b*d+a*c.
		nextA := new(big.Int).Mul(a, d)
		nextA.Add(nextA, new(big.Int).Mul(new(big.Int).Sub(b, a), c))
		nextB := new(big.Int).Mul(b, d)
		nextB.Add(nextB, new(big.Int).Mul(a, c))
		// Обе формулы используют старые a и b, поэтому заменяем их только здесь.
		a, b = nextA, nextB
	}
	return a
}

func check() {
	require := func(ok bool) {
		if !ok {
			panic("check failed")
		}
	}
	for _, p := range []int{0, 1, 2, 4, 8} {
		for _, n := range []int{2, 3, 4, 30, 121, 997} {
			// Для малых n проверяем решето независимым перебором делителей.
			expected := 0
			for k := 2; k <= n; k++ {
				prime := true
				for d := 2; d*d <= k; d++ {
					if k%d == 0 {
						prime = false
					}
				}
				if prime {
					expected = k
				}
			}
			require(largestPrime(n, p) == expected)
		}
		for _, n := range []int{0, 1, 5, 71} {
			// Готовое произведение используем только как эталон проверки.
			require(factorial(n, p).Cmp(new(big.Int).MulRange(1, int64(n))) == 0)
		}
		a, b := big.NewInt(0), big.NewInt(1)
		// Проверяем разбиение и объединение пар на первых 101 числах Фибоначчи.
		for n := 0; n <= 100; n++ {
			require(fibonacci(n, p).Cmp(a) == 0)
			a, b = b, new(big.Int).Add(a, b)
		}
	}
	fmt.Println("Task 3 checks passed: sieve, factorial, Fibonacci.")
}

func must(err error) {
	if err != nil {
		panic(err)
	}
}

// Общая часть замера: сам алгоритм передаётся функцией calculate.
func measure(name string, calculate func(int) *big.Int, repeats int, writer *csv.Writer) {
	expected := calculate(0)
	// workers=0 — эталон без создания пула.
	for _, workers := range []int{0, 1, 2, 4, 8} {
		total := 0.0
		for run := 0; run < repeats; run++ {
			started := time.Now()
			answer := calculate(workers)
			total += time.Since(started).Seconds()
			// Сравнение точного ответа выполняем после остановки таймера.
			if answer.Cmp(expected) != 0 {
				panic("wrong answer: " + name)
			}
		}
		mean := total / float64(repeats)
		must(writer.Write([]string{name, strconv.Itoa(workers),
			fmt.Sprintf("%.9f", mean), fmt.Sprintf("%.9f", mean)}))
		fmt.Printf("%s: workers=%d, time=%.6f s, correct=true\n", name, workers, mean)
	}
}

func main() {
	repeats := flag.Int("repeats", 3, "measurements per configuration")
	onlyCheck := flag.Bool("check", false, "check task 3")
	flag.Parse()
	if *onlyCheck {
		check()
		return
	}
	if *repeats < 1 {
		panic("repeats must be positive")
	}
	must(os.MkdirAll("results", 0755))

	// Параметры трёх опытов. Программу запускаем из папки lab4.
	file, err := os.Create("results/task3.csv")
	must(err)
	writer := csv.NewWriter(file)
	must(writer.Write([]string{"task", "workers", "mean_total_s", "mean_step_or_total_s"}))
	measure("prime", func(p int) *big.Int {
		// Оборачиваем int в big.Int только для общего интерфейса функции measure.
		return big.NewInt(int64(largestPrime(1000000, p)))
	}, *repeats, writer)
	measure("factorial", func(p int) *big.Int {
		return factorial(20000, p)
	}, *repeats, writer)
	measure("fibonacci", func(p int) *big.Int {
		return fibonacci(200000, p)
	}, *repeats, writer)
	writer.Flush()
	must(writer.Error())
	must(file.Close())

	// В сводке сохраняем битовые длины вместо многотысячных десятичных строк.
	summary := fmt.Sprintf("Task 3\nGo: %s\nGOMAXPROCS: %d\nRepeats: %d\nPrime <= 1000000: %d\n20000! bits: %d\nF(200000) bits: %d\nAll answers checked.\n",
		runtime.Version(), runtime.GOMAXPROCS(0), *repeats,
		largestPrime(1000000, 0), factorial(20000, 0).BitLen(), fibonacci(200000, 0).BitLen())
	must(os.WriteFile("results/task3.txt", []byte(summary), 0644))
	fmt.Print(summary)
}

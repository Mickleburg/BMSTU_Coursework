package main

import (
	"flag"
	"fmt"
	"math/rand"
	"os"
	"strings"
	"sync"
	"sync/atomic"
)

type node struct {
	value int
	next  atomic.Pointer[node] // Ссылку могут одновременно читать и менять разные работники.
}

type list struct {
	head    node       // Служебный узел; его значение не относится к данным списка.
	tail    *node      // Последний узел; изменяется только под writeMu.
	readMu  sync.Mutex // Для первой проверки наличия числа.
	writeMu sync.Mutex // Для повторной проверки и добавления в конец.
}

func newList() *list {
	result := &list{}
	// У пустого списка хвост совпадает со служебной головой.
	result.tail = &result.head
	return result
}

// Узлы не удаляются, значения после добавления не меняются.
// Атомарные ссылки позволяют читать список, пока другой работник дописывает хвост.
func (l *list) contains(value int) bool {
	// Начинаем с первого узла с данными, пропуская служебную голову.
	for current := l.head.next.Load(); current != nil; current = current.next.Load() {
		if current.value == value {
			return true
		}
	}
	return false
}

func (l *list) containsForRead(value int) bool {
	// Первая проверка проходит под отдельной блокировкой чтения.
	l.readMu.Lock()
	defer l.readMu.Unlock()
	return l.contains(value)
}

func (l *list) appendIfAbsent(value int) bool {
	// Только один писатель может проверять и менять хвост в этом участке.
	l.writeMu.Lock()
	defer l.writeMu.Unlock()

	// Между первой проверкой и захватом writeMu число мог добавить другой писатель.
	if l.contains(value) {
		return false
	}
	next := &node{value: value}
	// Сначала полностью создаём узел, затем публикуем ссылку на него.
	l.tail.next.Store(next)
	l.tail = next
	return true
}

func (l *list) add(value int) bool {
	if l.containsForRead(value) {
		return false
	}
	// readMu уже отпущен. При переходе к записи потребуется повторный поиск.
	return l.appendIfAbsent(value)
}

func run(workers, perWorker int, seed int64) (*list, int) {
	result := newList()
	added := make([]int, workers)
	var done sync.WaitGroup
	for i := 0; i < workers; i++ {
		done.Add(1)
		go func(index int) {
			defer done.Done()
			// Генератор принадлежит одному работнику, общей изменяемой случайности нет.
			rng := rand.New(rand.NewSource(seed + int64(index)))
			for j := 0; j < perWorker; j++ {
				// Intn не включает верхнюю границу: получаем числа от 0 до 1000.
				if result.add(rng.Intn(1001)) {
					// Каждый работник меняет только свой счётчик.
					added[index]++
				}
			}
		}(i)
	}
	done.Wait()
	// Теперь все счётчики заполнены, их можно суммировать без блокировки.
	total := 0
	for _, count := range added {
		total += count
	}
	return result, total
}

// Вызывается главным потоком после завершения всех писателей.
func verify(l *list, workers, perWorker int, seed int64) ([]int, error) {
	// Этот массив нужен только для проверки; сам список ищет значения обходом узлов.
	var seen [1001]bool
	var values []int
	for current := l.head.next.Load(); current != nil; current = current.next.Load() {
		if current.value < 0 || current.value > 1000 {
			return nil, fmt.Errorf("value outside [0,1000]: %d", current.value)
		}
		if seen[current.value] {
			return nil, fmt.Errorf("duplicate: %d", current.value)
		}
		seen[current.value] = true
		values = append(values, current.value)
	}
	if l.tail.next.Load() != nil {
		return nil, fmt.Errorf("tail is not the last node")
	}

	// Восстанавливаем входные числа по seed, чтобы найти не только повторы, но и потери.
	var expected [1001]bool
	for i := 0; i < workers; i++ {
		rng := rand.New(rand.NewSource(seed + int64(i)))
		for j := 0; j < perWorker; j++ {
			expected[rng.Intn(1001)] = true
		}
	}
	if seen != expected {
		return nil, fmt.Errorf("the list does not match the generated values")
	}
	return values, nil
}

func check() {
	// Проверяем края диапазона, повторы и порядок успешных вставок.
	l := newList()
	for _, value := range []int{0, 1000, 0, 42, 1000} {
		l.add(value)
	}
	var values []int
	for current := l.head.next.Load(); current != nil; current = current.next.Load() {
		values = append(values, current.value)
	}
	if fmt.Sprint(values) != "[0 1000 42]" {
		panic("wrong insertion order or a duplicate")
	}

	// Все 16 читателей должны увидеть отсутствие 42 до начала записи.
	// Затем повторная проверка под writeMu должна оставить только один узел.
	l = newList()
	var readers, writers sync.WaitGroup
	startWrite := make(chan struct{})
	readers.Add(16)
	writers.Add(16)
	for i := 0; i < 16; i++ {
		go func() {
			defer writers.Done()
			if l.containsForRead(42) {
				panic("number added before the write phase")
			}
			readers.Done()
			<-startWrite
			l.appendIfAbsent(42)
		}()
	}
	readers.Wait()
	// Разрешаем запись, когда все закончили первую проверку.
	close(startWrite)
	writers.Wait()
	first := l.head.next.Load()
	if first == nil || first.value != 42 || first.next.Load() != nil {
		panic("the second membership check failed")
	}

	for _, p := range []int{1, 2, 4, 8, 16} {
		// В том числе пустой ввод и большое число попыток с неизбежными повторами.
		for _, count := range []int{0, 1, 300, 3000} {
			l, added := run(p, count, 1)
			values, err := verify(l, p, count, 1)
			if err != nil {
				panic(err)
			}
			if len(values) != added {
				panic("wrong count of successful appends")
			}
		}
	}
	fmt.Println("Task 2 checks passed: range, order, repeated values, concurrent recheck, no missing values.")
}

func main() {
	workers := flag.Int("workers", 8, "number of goroutines")
	count := flag.Int("count", 5000, "numbers generated by each goroutine")
	seed := flag.Int64("seed", 1, "base seed")
	onlyCheck := flag.Bool("check", false, "check task 2")
	flag.Parse()
	if *onlyCheck {
		check()
		return
	}
	if *workers < 1 || *count < 0 {
		panic("workers must be positive; count must be nonnegative")
	}
	l, added := run(*workers, *count, *seed)
	// run уже дождался работников. Итоговый обход делает главный поток.
	values, err := verify(l, *workers, *count, *seed)
	if err != nil {
		panic(err)
	}
	if added != len(values) {
		// Число успешных добавлений должно совпадать с фактическим числом узлов.
		panic("wrong count of successful appends")
	}
	summary := fmt.Sprintf("Task 2\nWorkers: %d\nNumbers per worker: %d\nSeed: %d\nUnique values: %d\nSuccessful appends: %d\nDuplicates: 0\nMissing values: 0\n",
		*workers, *count, *seed, len(values), added)
	fmt.Print(summary)
	// Полный список сохраняем в файл, в консоли показываем только первые значения.
	var text strings.Builder
	text.WriteString(summary)
	fmt.Fprintln(&text, "List in insertion order:")
	fmt.Fprintln(&text, values)
	if err := os.MkdirAll("results", 0755); err != nil {
		panic(err)
	}
	if err := os.WriteFile("results/task2.txt", []byte(text.String()), 0644); err != nil {
		panic(err)
	}
	fmt.Println("First values:", values[:min(20, len(values))])
}
